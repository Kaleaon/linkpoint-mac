import Foundation

// Mirror cycle 461 (macOS): pinned vectors transcribing
// Android InventoryStreamingAndShoppingTest (PR #117A,
// c99b1162) — rezObjectPacksAuthenticMetadataAndNonZeroCrc32,
// messagesParseDecodesUpdateCreateInventoryItemAnd
// BulkUpdateInventory, and the buy/streaming assertions of
// sessionStreamsLiveInventoryPacketsParsesMetadataAnd
// HardensBuyObject — adapted to the pure macOS core (no live
// session/FakeSim here; that wiring is gap G-461-1). Pinned,
// not executed here — no Xcode/swiftc, Apple proof pending,
// UNVERIFIED-ON-APPLE.

enum MacInventoryStreamingTestVectors {
    static func pinnedVectors461() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias S = MacInventoryStreaming
        func uuid(_ s: String) -> UUID { UUID(uuidString: s)! }
        let null = S.nullUuid
        let agent = uuid("11111111-2222-3333-4444-555555555555")
        let session = uuid("66666666-7777-8888-9999-aaaaaaaaaaaa")
        let objectsId = "00000000-0000-4000-8000-000000000006"
        let receivedId = "00000000-0000-4000-8000-000000000050"
        let rootId = "00000000-0000-4000-8000-000000000001"

        // rezObjectPacksAuthenticMetadataAndNonZeroCrc32
        let item = MacInventoryItem(
            id: "aaaaaaaa-1111-4111-8111-111111111111",
            parentId: objectsId, name: "Cyberpunk Box",
            assetType: 6, invType: 6, description: "Unpack me",
            assetId: "dddddddd-4444-4444-8444-444444444444",
            flags: 0x10,
            creatorId: "bbbbbbbb-2222-4222-8222-222222222222",
            ownerId: "11111111-2222-3333-4444-555555555555",
            groupId: "cccccccc-3333-4333-8333-333333333333",
            baseMask: 0x0008C000, ownerMask: 0x0008C000,
            groupMask: 0x00008000, everyoneMask: 0,
            nextOwnerMask: 0x00008000, saleType: 2,
            salePrice: 250, creationDate: 1710000000)
        check("crcNonZero", item.effectiveCrc32 != 0)
        // Exact value, python mirror of LLInventoryItem CRC.
        check("crcExact", item.effectiveCrc32 == 0x7AAD497A)
        check("crcStoredWins",
              MacInventoryItem(
                id: item.id, parentId: item.parentId,
                name: item.name, assetType: 6, invType: 6,
                description: "", assetId: item.assetId,
                crc32: 0x12345678).effectiveCrc32 == 0x12345678)
        let rez = S.rezInventoryItemMessage(
            agentId: agent, sessionId: session, item: item,
            rayStart: (128, 128, 25.5), rayEnd: (130, 128, 25))
        check("rezId", rez.id == S.rezObjectId && rez.reliable)
        var r = MacWireReader(rez.body)
        check("rezAgent", r.uuid() == agent)
        check("rezSession", r.uuid() == session)
        check("rezGroup",
              r.uuid() == uuid("cccccccc-3333-4333-8333-333333333333"))
        check("rezFromTask", r.uuid()?.uuidString.lowercased() == null)
        check("rezBypass", r.u8() == 1)
        _ = r.vec3(); _ = r.vec3()
        check("rezRayTarget", r.uuid()?.uuidString.lowercased() == null)
        check("rezRayEndIsIntersection", r.u8() == 0)
        check("rezSelected", r.u8() == 1)
        check("rezRemoveItem", r.u8() == 0)
        check("rezItemFlags", r.u32() == 0x10)
        check("rezDataGroupMask", r.u32() == 0x00008000)
        check("rezDataEveryoneMask", r.u32() == 0)
        check("rezDataNextOwnerMask", r.u32() == 0x00008000)
        check("rezItemId",
              r.uuid() == uuid("aaaaaaaa-1111-4111-8111-111111111111"))
        check("rezFolderId", r.uuid() == uuid(objectsId))
        check("rezCreator",
              r.uuid() == uuid("bbbbbbbb-2222-4222-8222-222222222222"))
        check("rezOwner", r.uuid() == agent)
        check("rezInvGroup",
              r.uuid() == uuid("cccccccc-3333-4333-8333-333333333333"))
        check("rezBaseMask", r.u32() == 0x0008C000)
        check("rezOwnerMask", r.u32() == 0x0008C000)
        check("rezGroupMask", r.u32() == 0x00008000)
        check("rezEveryoneMask", r.u32() == 0)
        check("rezNextOwnerMask", r.u32() == 0x00008000)
        check("rezGroupOwned", r.bool() == false)
        check("rezAsset",
              r.uuid() == uuid("dddddddd-4444-4444-8444-444444444444"))
        check("rezType", r.u8() == 6)
        check("rezInvType", r.u8() == 6)
        check("rezFlags", r.u32() == 0x10)
        check("rezSaleType", r.u8() == 2)
        check("rezSalePrice", r.s32() == 250)
        check("rezName", r.str1() == "Cyberpunk Box")
        check("rezDesc", r.str1() == "Unpack me")
        check("rezCreation", r.s32() == 1710000000)
        check("rezCrc", r.u32() == item.effectiveCrc32)
        check("rezRemaining", r.remaining == 0)

        // messagesParseDecodesUpdateCreateInventoryItemAnd
        // BulkUpdateInventory (Android fixture values)
        let tx = uuid("22222222-3333-4444-8555-666666666666")
        let uciItemId = uuid("33333333-4444-4555-8666-777777777777")
        let creator = uuid("44444444-5555-4666-8777-888888888888")
        let asset = uuid("55555555-6666-4777-8888-999999999999")
        var w = MacWireWriter()
        w.uuid(agent); w.bool(true); w.uuid(tx); w.u8(1)
        w.uuid(uciItemId); w.uuid(uuid(objectsId)); w.u32(42)
        w.uuid(creator); w.uuid(agent); w.uuid(uuid(null))
        w.u32(0x7FFFFFFF); w.u32(0x0008C000); w.u32(0); w.u32(0)
        w.u32(0x00008000); w.bool(false); w.uuid(asset)
        w.u8(6); w.u8(6); w.u32(3); w.u8(2); w.s32(150)
        w.str1("Jacket [M]"); w.str1("Mesh jacket")
        w.s32(1700001234); w.u32(0x12345678)
        let uci = S.decodeUpdateCreateInventoryItem(w.bytes)
        check("uciAgent", uci?.agentId == agent.uuidString.lowercased())
        check("uciApproved", uci?.simApproved == true)
        check("uciCount", uci?.items.count == 1)
        check("uciItemId",
              uci?.items.first?.id == uciItemId.uuidString.lowercased())
        check("uciFolder", uci?.items.first?.parentId == objectsId)
        check("uciCreator",
              uci?.items.first?.creatorId
                == creator.uuidString.lowercased())
        check("uciNextMask", uci?.items.first?.nextOwnerMask == 0x8000)
        check("uciSale", uci?.items.first?.saleType == 2
              && uci?.items.first?.salePrice == 150)
        check("uciName", uci?.items.first?.name == "Jacket [M]")
        check("uciCreation", uci?.items.first?.creationDate == 1700001234)
        check("uciCrc", uci?.items.first?.crc32 == 0x12345678)
        check("uciTruncated",
              S.decodeUpdateCreateInventoryItem(
                Array(w.bytes.dropLast(3))) == nil)

        let bulkFolderId = "77777777-8888-4999-8aaa-bbbbbbbbbbbb"
        let bulkItemId = "88888888-9999-4aaa-8bbb-cccccccccccc"
        var bw = MacWireWriter()
        bw.uuid(agent); bw.uuid(tx); bw.u8(1)
        bw.uuid(uuid(bulkFolderId)); bw.uuid(uuid(receivedId))
        bw.u8(0xFF) // s8 -1
        bw.str1("Cyberpunk Jacket Vendor")
        bw.u8(1)
        bw.uuid(uuid(bulkItemId)); bw.u32(7) // CallbackID first
        bw.uuid(uuid(bulkFolderId))
        bw.uuid(creator); bw.uuid(agent); bw.uuid(uuid(null))
        bw.u32(0x7FFFFFFF); bw.u32(0x7FFFFFFF); bw.u32(0); bw.u32(0)
        bw.u32(0x0000C000); bw.bool(false); bw.uuid(uuid(null))
        bw.u8(7); bw.u8(7); bw.u32(0); bw.u8(0); bw.s32(0)
        bw.str1("Styling Guide"); bw.str1("")
        bw.s32(1700009999); bw.u32(0x87654321)
        let bulk = S.decodeBulkUpdateInventory(bw.bytes)
        check("bulkFolderCount", bulk?.folders.count == 1)
        check("bulkFolderId", bulk?.folders.first?.id == bulkFolderId)
        check("bulkFolderParent",
              bulk?.folders.first?.parentId == receivedId)
        check("bulkFolderType", bulk?.folders.first?.typeDefault == -1)
        check("bulkFolderName",
              bulk?.folders.first?.name == "Cyberpunk Jacket Vendor")
        check("bulkItemCount", bulk?.items.count == 1)
        check("bulkItemId", bulk?.items.first?.id == bulkItemId)
        check("bulkItemParent",
              bulk?.items.first?.parentId == bulkFolderId)
        check("bulkItemType", bulk?.items.first?.assetType == 7)
        check("bulkItemName", bulk?.items.first?.name == "Styling Guide")
        check("bulkItemAssetNil", bulk?.items.first?.assetId == nil)
        check("bulkNextMask", bulk?.items.first?.nextOwnerMask == 0xC000)
        check("bulkCrc", bulk?.items.first?.crc32 == 0x87654321)

        // Live merge + delivery event
        let state0 = MacInventoryState(
            rootId: rootId,
            folders: [
                rootId: MacInventoryFolder(
                    id: rootId, parentId: nil, name: "My Inventory",
                    typeDefault: 8, version: 1),
                objectsId: MacInventoryFolder(
                    id: objectsId, parentId: rootId, name: "Objects",
                    typeDefault: 6, version: 1),
                receivedId: MacInventoryFolder(
                    id: receivedId, parentId: rootId,
                    name: "Received Items", typeDefault: 50,
                    version: 1),
            ],
            items: [objectsId: [item]])
        check("mergeEmptyNoEvent",
              S.mergeLiveInventoryUpdate(
                state: state0, folders: [], items: []).event == nil)
        let delivered = MacInventoryItem(
            id: "99999999-aaaa-4bbb-8ccc-dddddddddddd",
            parentId: receivedId, name: "Live Delivered Jacket",
            assetType: 5, invType: 18, description: "",
            assetId: nil, creatorId: creator.uuidString.lowercased())
        let moved = MacInventoryItem(
            id: item.id, parentId: receivedId, name: "aaa moved",
            assetType: 6, invType: 6, description: "",
            assetId: item.assetId)
        let merged = S.mergeLiveInventoryUpdate(
            state: state0,
            folders: [MacInventoryFolder(
                id: receivedId, parentId: nil, name: "",
                typeDefault: -1, version: 0),
                      MacInventoryFolder(
                id: null, parentId: rootId, name: "skip",
                typeDefault: -1, version: 0)],
            items: [delivered, moved])
        check("mergeFolderPreserved",
              merged.state.folders[receivedId]?.name
                == "Received Items"
              && merged.state.folders[receivedId]?.typeDefault == 50
              && merged.state.folders[receivedId]?.parentId == rootId
              && merged.state.folders[receivedId]?.version == 1)
        check("mergeNullFolderSkipped", merged.state.folders[null] == nil)
        check("mergeDelivered",
              (merged.state.items[receivedId] ?? []).contains(
                where: { $0.id == delivered.id
                    && $0.name == "Live Delivered Jacket" }))
        check("mergeMovedOut",
              !(merged.state.items[objectsId] ?? []).contains(
                where: { $0.id == item.id }))
        check("mergeSorted",
              merged.state.items[receivedId]?.first?.id == moved.id)
        check("mergeCrcFilled",
              (merged.state.items[receivedId] ?? []).allSatisfy(
                { $0.crc32 != 0 }))
        check("mergeEventTouched",
              merged.event?.folderIds.contains(receivedId) == true
              && merged.event?.folderIds.contains(rootId) == true)

        // Buy core
        check("receivedFolder",
              S.receivedItemsOrObjectsFolderId(state0) == receivedId)
        let rejected = S.buyObjectPlan(
            connected: true, agentId: agent, sessionId: session,
            state: state0, localId: 501, saleType: 3,
            salePrice: 80, balance: 50)
        check("buyInsufficient",
              rejected.result == .insufficientBalance(
                balance: 50, price: 80)
              && rejected.sends.isEmpty
              && rejected.errorNotice
                == "Insufficient L$ balance (need L$80, have L$50).")
        check("buyInvalid",
              S.buyObjectPlan(
                connected: true, agentId: agent,
                sessionId: session, state: state0, localId: 1,
                saleType: 0, salePrice: 0, balance: 10).result
                == .invalidSale(
                    reason: "Object is not validly listed for sale."))
        check("buyDisconnected",
              S.buyObjectPlan(
                connected: false, agentId: agent,
                sessionId: session, state: state0, localId: 1,
                saleType: 2, salePrice: 1, balance: 10).result
                == .disconnected)
        let syncContents = S.buyObjectPlan(
            connected: true, agentId: agent, sessionId: session,
            state: state0, localId: 501, saleType: 3,
            salePrice: 80, balance: 1000)
        check("buySyncContents",
              syncContents.result == .sent(
                destinationFolderId: receivedId, notice: nil)
              && syncContents.needsContentsFolderCreation
              && syncContents.sends.isEmpty)
        let createdFolderId = "00000000-0000-4000-8000-000000000099"
        let sent = S.buyObjectAsyncPlan(
            connected: true, agentId: agent, sessionId: session,
            state: state0, localId: 501, saleType: 3,
            salePrice: 80, balance: 1000,
            objectName: "Vendor", noticeId: 9, timestampMs: 42,
            contentsFolderId: createdFolderId)
        if case .sent(let dest, let notice) = sent.result {
            check("buySentDest", dest == createdFolderId)
            check("buyNotice", notice?.direction == .outgoing
                  && notice?.amount == 80
                  && notice?.description
                    == "Object purchase (Contents)")
        } else {
            check("buySentDest", false)
            check("buyNotice", false)
        }
        check("buySends",
              sent.sends.map(\.id)
                == [S.objectBuyId, S.moneyBalanceRequestId]
              && sent.sends.allSatisfy(\.reliable))
        var br = MacWireReader(sent.sends.first?.body ?? [])
        _ = br.uuid(); _ = br.uuid(); _ = br.uuid()
        check("buyCategory",
              br.uuid() == uuid(createdFolderId))
        check("buyCount", br.u8() == 1)
        check("buyLocalId", br.u32() == 501)
        check("buySaleType", br.u8() == 3)
        check("buySalePrice", br.s32() == 80)
        let copy = S.buyObjectPlan(
            connected: true, agentId: agent, sessionId: session,
            state: state0, localId: 7, saleType: 2,
            salePrice: 0, balance: nil)
        check("buyCopyFreeToObjects",
              copy.result == .sent(
                destinationFolderId: objectsId, notice: nil)
              && copy.sends.count == 2)
        check("buyUnknownBalanceAllowed",
              S.buyObjectPlan(
                connected: true, agentId: agent,
                sessionId: session, state: state0, localId: 7,
                saleType: 1, salePrice: 999, balance: nil)
                .sends.count == 2)

        // Sale overwrite + AIS parsing
        let reset = S.saleFieldsAfterObjectUpdate(
            existingSaleType: 2, existingSalePrice: 150,
            incomingSaleType: 0, incomingSalePrice: 0)
        check("saleResetWins",
              reset.saleType == 0 && reset.salePrice == 0)
        check("parseSaleStrings",
              S.parseSaleType(rawString: " orig ") == 1
              && S.parseSaleType(rawString: "COPY") == 2
              && S.parseSaleType(rawString: "cntn") == 3
              && S.parseSaleType(rawString: "not") == 0
              && S.parseSaleType(rawString: "bogus") == 0
              && S.parseSaleType(rawNumber: 2) == 2
              && S.parseSaleType(rawString: nil) == 0)
        // Cycle 610: invalid sale types never parse as a
        // listing (4/99/-2 normalize to 0 not-for-sale).
        check("parseSaleInvalid",
              S.parseSaleType(rawNumber: 4) == 0
              && S.parseSaleType(rawNumber: 99) == 0
              && S.parseSaleType(rawNumber: -1) == 0
              && S.parseSaleType(rawNumber: 0) == 0
              && S.parseSaleType(rawNumber: 3) == 3
              && S.parseSaleType(rawString: "4") == 0
              && S.parseSaleType(rawString: " 99 ") == 0
              && S.parseSaleType(rawString: "-2") == 0)
        let invalidMerge = S.saleFieldsAfterObjectUpdate(
            existingSaleType: 2, existingSalePrice: 150,
            incomingSaleType: 4, incomingSalePrice: 500)
        check("saleMergeInvalid",
              invalidMerge.saleType == 0
              && invalidMerge.salePrice == 0)
        let negPrice = S.saleFieldsAfterObjectUpdate(
            existingSaleType: 0, existingSalePrice: 0,
            incomingSaleType: 2, incomingSalePrice: -5)
        check("saleMergeNegPrice",
              negPrice.saleType == 2 && negPrice.salePrice == 0)
        check("parseCreation",
              S.parseCreationDate(rawString: "1712345678") == 1712345678
              && S.parseCreationDate(
                rawString: "2024-04-05T19:34:38Z") == 1712345678
              && S.parseCreationDate(rawString: "bogus") == 0
              && S.parseCreationDate(epochSeconds: nil) == 0)
        let meta = S.aisItemMetadata(
            agentId: agent.uuidString.lowercased(),
            itemId: delivered.id, parentId: receivedId,
            assetId: nil, assetType: 5, invType: 18,
            saleType: 2, salePrice: 199,
            creationDate: 1712345678)
        check("aisDefaults",
              meta.creatorId == null
              && meta.ownerId == agent.uuidString.lowercased()
              && meta.baseMask == 0x7FFFFFFF
              && meta.ownerMask == 0x7FFFFFFF
              && meta.groupMask == 0 && meta.everyoneMask == 0
              && meta.nextOwnerMask == 0x7FFFFFFF
              && meta.crc32 != 0)
        check("aisParsedCrcKept",
              S.aisItemMetadata(
                agentId: agent.uuidString.lowercased(),
                itemId: delivered.id, parentId: receivedId,
                assetId: nil, assetType: 5, invType: 18,
                parsedCrc: 0xABCDEF01).crc32 == 0xABCDEF01)

        return failures
    }
}

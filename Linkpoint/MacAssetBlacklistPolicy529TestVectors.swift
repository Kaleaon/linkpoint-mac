// Mirror cycle 529 pinned vectors — MacAssetBlacklistPolicy529.
// Origin PR #388 store/codec/manager semantics re-expressed for macOS.
// UNVERIFIED-ON-APPLE (no Xcode here; first run is catch-up G-529-2).

import Foundation

enum MacAssetBlacklistPolicy529Vectors {
    static func pinnedVectors529() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        func uuid(_ tail: String) -> UUID {
            UUID(uuidString: "11111111-2222-3333-4444-5555555555" + tail)!
        }
        let selfId = uuid("01")
        let objId = uuid("02")
        let avId = uuid("03")
        let texId = uuid("04")
        let sndId = uuid("05")
        func entry(_ id: UUID, _ name: String, _ kind: MacAssetBlacklistKind529,
                   _ ts: Int64, region: String = "Hippo Hollow")
            -> MacAssetBlacklistEntry529 {
            MacAssetBlacklistEntry529(id: id, name: name, kind: kind,
                                      regionName: region, timestampMs: ts)
        }

        // Kind wire parse: case/space tolerant, unknown -> nil (not OBJECT).
        check("kindObject", MacAssetBlacklistKind529.parse(wireKey: " object ") == .object)
        check("kindAvatarCaps", MacAssetBlacklistKind529.parse(wireKey: "AVATAR") == .avatar)
        check("kindUnknownNil", MacAssetBlacklistKind529.parse(wireKey: "mesh") == nil)
        check("kindNilNil", MacAssetBlacklistKind529.parse(wireKey: nil) == nil)
        check("kindLabel", MacAssetBlacklistKind529.texture.label == "Texture")

        // Entry normalization: trim + caps + negative timestamp floor.
        let long = entry(objId, "  " + String(repeating: "x", count: 200) + "  ",
                         .object, -5, region: String(repeating: "r", count: 200))
        check("entryNameCap", long.name.count == 160)
        check("entryRegionCap", long.regionName.count == 120)
        check("entryTsFloor", long.timestampMs == 0)

        // Store: temp add, self/zero rejection, permanent shadow rule.
        var store = MacAssetBlacklistStore529()
        check("addTemp", store.addTemporary(entry(objId, "Grief Cube", .object, 100),
                                            selfAvatarId: selfId))
        check("addTempVersion", store.version == 1)
        check("addTempDupeNoBump",
              store.addTemporary(entry(objId, "Grief Cube", .object, 100),
                                 selfAvatarId: selfId) && store.version == 1)
        check("addSelfRejected",
              !store.addTemporary(entry(selfId, "Me", .avatar, 100), selfAvatarId: selfId))
        check("addZeroRejected",
              !store.addPermanent(entry(MacAssetBlacklistEntry529.zeroId, "Zero", .object, 100)))
        check("promote", store.addPermanent(entry(objId, "Grief Cube", .object, 200),
                                            selfAvatarId: selfId))
        check("promotedNotTemp", !store.snapshot.isTemporary(objId)
              && store.snapshot.isPermanent(objId))
        check("tempShadowRejected",
              !store.addTemporary(entry(objId, "Grief Cube", .object, 300),
                                  selfAvatarId: selfId))

        // Snapshot typed sets.
        _ = store.addTemporary(entry(texId, "Bad Tex", .texture, 400))
        _ = store.addTemporary(entry(sndId, "Loud", .sound, 500))
        _ = store.addTemporary(entry(avId, "Griefer", .avatar, 600))
        let snap = store.snapshot
        check("snapObjAv", snap.objectAndAvatarIds == [objId, avId])
        check("snapTex", snap.textureIds == [texId])
        check("snapSnd", snap.soundIds == [sndId])
        check("snapAll", snap.allIds == [objId, avId, texId, sndId])
        check("snapNewestFirst", snap.temporaryEntries.first?.id == avId)

        // Clear temp keeps permanent; restore removes both scopes.
        check("clearTemp", store.clearTemporary() && store.snapshot.isPermanent(objId)
              && store.snapshot.temporaryEntries.isEmpty)
        check("clearTempNoop", !store.clearTemporary())
        check("restore", store.remove(objId) && store.snapshot.isEmpty)
        check("restoreMissing", !store.remove(objId))

        // loadPermanent: self filtered, temp duplicates dropped, no-op stable.
        var store2 = MacAssetBlacklistStore529()
        _ = store2.addTemporary(entry(objId, "Cube", .object, 100))
        _ = store2.addTemporary(entry(avId, "Av", .avatar, 100))
        store2.loadPermanent([entry(objId, "Cube", .object, 200),
                              entry(selfId, "Me", .avatar, 200)],
                             selfAvatarId: selfId)
        check("loadPermSelfFiltered", !store2.snapshot.contains(selfId))
        check("loadPermTempDupeDropped", !store2.snapshot.isTemporary(objId)
              && store2.snapshot.isTemporary(avId))
        let vBefore = store2.version
        store2.loadPermanent([entry(objId, "Cube", .object, 200)],
                             selfAvatarId: selfId)
        check("loadPermNoopNoBump", store2.version == vBefore)
        store2.loadPermanent([], clearTemporary: true)
        check("loadPermClearTemp", store2.snapshot.isEmpty)
        check("clearAllNoop", !store2.clearAll())

        // Initial permanent self-filter (origin init only filters zero).
        let store3 = MacAssetBlacklistStore529(
            initialPermanent: [entry(selfId, "Me", .avatar, 1),
                               entry(objId, "Cube", .object, 1)],
            selfAvatarId: selfId)
        check("initSelfFiltered", store3.snapshot.permanentIds == [objId])

        // Codec round-trip + dropped-row accounting.
        let encoded = MacAssetBlacklistCodec529.encode(
            [entry(objId, "Cube", .object, 123), entry(texId, "Tex", .texture, 456)])
        let decoded = MacAssetBlacklistCodec529.decode(encoded)
        check("codecRoundTrip", !decoded.malformed && decoded.droppedCount == 0
              && decoded.entries.count == 2
              && decoded.entries[1].kind == .texture
              && decoded.entries[0].timestampMs == 123)
        let messy = MacAssetBlacklistCodec529.decode("""
        [{"id":"\(objId.uuidString)","name":"A","type":"object","regionName":"R","timestampMs":1},
         {"id":"\(objId.uuidString)","name":"Dupe","type":"avatar","regionName":"R","timestampMs":2},
         {"id":"not-a-uuid","name":"Bad","type":"object","regionName":"","timestampMs":3},
         {"id":"\(texId.uuidString)","name":"Odd","type":"mesh","regionName":"","timestampMs":4},
         {"id":"00000000-0000-0000-0000-000000000000","name":"Zero","type":"sound","regionName":"","timestampMs":5}]
        """)
        check("codecDropped", messy.entries.count == 1 && messy.droppedCount == 4
              && !messy.malformed)
        check("codecMalformed", MacAssetBlacklistCodec529.decode("{oops").malformed)
        check("codecBlank", MacAssetBlacklistCodec529.decode("  ").entries.isEmpty
              && !MacAssetBlacklistCodec529.decode(nil).malformed)
        check("fileStem", MacAssetBlacklistCodec529.accountFileStem(
                accountKey: "Joe Resident@Second Life")
              == "asset_blacklist_v1_Joe_Resident_Second_Life")
        check("fileStemDefault", MacAssetBlacklistCodec529.accountFileStem(accountKey: "///")
              == "asset_blacklist_v1_default")

        // Parent-chain derender: child of derendered root, depth cap 8,
        // self avatar protected, self ancestor skipped but walk continues.
        func node(_ local: Int64, _ full: UUID?, avatar: Bool = false,
                  parent: Int64 = 0) -> MacAssetBlacklistNode529 {
            MacAssetBlacklistNode529(localId: local, fullId: full,
                                     isAvatar: avatar, parentLocalId: parent)
        }
        var lookup: [Int64: MacAssetBlacklistNode529] = [:]
        for i in 1...12 {
            lookup[Int64(i)] = node(Int64(i), uuid(String(format: "%02d", 20 + i)),
                                    parent: i < 12 ? Int64(i + 1) : 0)
        }
        let rootId = lookup[12]!.fullId!
        let nearId = lookup[9]!.fullId!
        check("chainWithinDepth", MacAssetBlacklistDerender529.isDerendered(
            node: lookup[1]!, lookup: lookup, derenderedIds: [nearId]))
        check("chainBeyondDepth", !MacAssetBlacklistDerender529.isDerendered(
            node: lookup[1]!, lookup: lookup, derenderedIds: [rootId]))
        check("chainSelfAvatar", !MacAssetBlacklistDerender529.isDerendered(
            node: node(99, selfId, avatar: true, parent: 12), lookup: lookup,
            derenderedIds: [selfId, rootId], selfAvatarId: selfId))
        check("chainSelfAncestorSkipped", MacAssetBlacklistDerender529.isDerendered(
            node: node(98, objId, parent: 97),
            lookup: [97: node(97, selfId, avatar: true, parent: 12),
                     12: lookup[12]!],
            derenderedIds: [selfId, rootId], selfAvatarId: selfId))
        check("chainEmptySet", !MacAssetBlacklistDerender529.isDerendered(
            node: lookup[1]!, lookup: lookup, derenderedIds: []))
        check("chainCycleTerminates", !MacAssetBlacklistDerender529.isDerendered(
            node: node(50, objId, parent: 51),
            lookup: [50: node(50, objId, parent: 51),
                     51: node(51, avId, parent: 50)],
            derenderedIds: [texId]))

        // Manager rows: scope/kind/query filters, newest first.
        let mgrSnap = MacAssetBlacklistSnapshot529(
            temporary: [entry(objId, "Grief Cube", .object, 100),
                        entry(texId, "Bad Tex", .texture, 300)],
            permanent: [entry(avId, "Griefer", .avatar, 200, region: "Sandbox")])
        check("mgrAll", MacAssetBlacklistManager529.rows(snapshot: mgrSnap).count == 3)
        check("mgrNewest", MacAssetBlacklistManager529.rows(snapshot: mgrSnap)
              .first?.entry.id == texId)
        check("mgrTempScope", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, scope: .temporary).count == 2)
        check("mgrPermScope", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, scope: .permanent).first?.isPermanent == true)
        check("mgrKind", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, kind: .avatar).count == 1)
        check("mgrQueryName", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, query: "grief").count == 2)
        check("mgrQueryRegion", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, query: "sandbox").count == 1)
        check("mgrQueryKindLabel", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, query: "texture").count == 1)
        check("mgrQueryUuid", MacAssetBlacklistManager529.rows(
                snapshot: mgrSnap, query: String(objId.uuidString.suffix(4))).count == 1)

        // Context actions + lifecycle decisions.
        check("ctxSelf", MacAssetBlacklistManager529.contextActions(
                isSelf: true, isTemporary: false, isPermanent: false).isEmpty)
        check("ctxFresh", MacAssetBlacklistManager529.contextActions(
                isSelf: false, isTemporary: false, isPermanent: false)
              == ["Derender (Temp)", "Derender (Perm)"])
        check("ctxTemp", MacAssetBlacklistManager529.contextActions(
                isSelf: false, isTemporary: true, isPermanent: false)
              == ["Derender (Perm)", "Restore"])
        check("ctxPerm", MacAssetBlacklistManager529.contextActions(
                isSelf: false, isTemporary: false, isPermanent: true) == ["Restore"])
        let life = MacAssetBlacklistLifecyclePolicy529.self
        check("lifeConnected", life.decision(for: .connected)
              == MacAssetBlacklistLifecycle529(clearTemporary: true, reloadPermanent: true))
        check("lifeLogout", life.decision(for: .logout).clearTemporary)
        check("lifeRegionChange", life.decision(
                for: .regionChanged(oldHandle: 10, newHandle: 20)).clearTemporary)
        check("lifeRegionSame", !life.decision(
                for: .regionChanged(oldHandle: 10, newHandle: 10)).clearTemporary)
        check("lifeRegionFirst", !life.decision(
                for: .regionChanged(oldHandle: nil, newHandle: 20)).clearTemporary)
        check("lifeRegionLost", !life.decision(
                for: .regionChanged(oldHandle: 10, newHandle: nil)).clearTemporary)

        return failures
    }
}

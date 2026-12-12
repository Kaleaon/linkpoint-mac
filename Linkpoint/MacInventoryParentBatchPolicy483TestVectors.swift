import Foundation

// Mirror cycle 483 pinned vectors: inventory parent-batch
// sort (Android PR #194). Pure Foundation; verified on this
// VM by the python mirror in docs/MIRROR-CYCLE-483.md
// (no Xcode — UNVERIFIED-ON-APPLE).

enum MacInventoryParentBatchPolicy483TestVectors {
    static func pinnedVectors483() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacInventoryParentBatchPolicy483
        func item(_ id: String, _ parent: String, _ name: String,
                  crc: UInt32 = 7) -> MacInventoryItem {
            MacInventoryItem(id: id, parentId: parent, name: name,
                             assetType: 6, invType: 6,
                             description: "", assetId: nil,
                             crc32: crc)
        }
        let a = "folder-a", b = "folder-b", c = "folder-c"
        func names(_ r: MacInventoryBatchMergeResult483,
                   _ fid: String) -> [String] {
            (r.state.items[fid] ?? []).map { $0.name }
        }

        // Empty everything: no-op, no event.
        let empty = P.mergeLiveBatch(
            state: MacInventoryState(),
            index: MacInventoryParentIndex483(),
            folders: [], items: [])
        out["emptyNoOp"] = empty.event == nil
            && empty.sortedFolderIds.isEmpty

        // Batch into two folders: each sorted once, in
        // first-touch order; case-insensitive name order.
        let seed = MacInventoryState(items: [
            a: [item("i1", a, "delta")],
            b: [item("i2", b, "Echo")],
        ])
        let r1 = P.mergeLiveBatch(
            state: seed,
            index: MacInventoryParentIndex483.build(from: seed),
            folders: [],
            items: [item("i3", b, "apple"), item("i4", a, "Beta"),
                    item("i5", b, "cherry"), item("i6", a, "alpha")])
        out["batchSortOncePerFolder"] =
            r1.sortedFolderIds == [b, a]
            && names(r1, a) == ["alpha", "Beta", "delta"]
            && names(r1, b) == ["apple", "cherry", "Echo"]
            && r1.event?.folderIds == [a, b]
            && r1.index.parent(of: "i3") == b

        // Stability: equal lowercase names keep pre-sort
        // order (existing first, then batch append order);
        // no id/creation tie-break.
        let tieSeed = MacInventoryState(items: [
            a: [item("t1", a, "Same"), item("t2", a, "apple")],
        ])
        let r2 = P.mergeLiveBatch(
            state: tieSeed,
            index: MacInventoryParentIndex483.build(from: tieSeed),
            folders: [],
            items: [item("t3", a, "same"), item("t4", a, "SAME")])
        out["stableEqualNames"] =
            (r2.state.items[a] ?? []).map { $0.id }
                == ["t2", "t1", "t3", "t4"]

        // Cross-folder move via index; source not touched;
        // second hop tracks the first (Android test shape).
        let r3 = P.mergeLiveBatch(
            state: r1.state, index: r1.index, folders: [],
            items: [item("i1", b, "delta", crc: 0)])
        let moved = (r3.state.items[b] ?? [])
            .first { $0.id == "i1" }
        out["moveViaIndex"] = names(r3, a) == ["alpha", "Beta"]
            && names(r3, b) == ["apple", "cherry", "delta", "Echo"]
            && r3.event?.folderIds == [b]
            && moved != nil && moved!.crc32 != 0
            && r3.index.parent(of: "i1") == b
        let r4 = P.mergeLiveBatch(
            state: r3.state, index: r3.index, folders: [],
            items: [item("i1", c, "delta", crc: 303)])
        out["secondHop"] = names(r4, c) == ["delta"]
            && !(r4.state.items[b] ?? []).contains { $0.id == "i1" }
            && r4.index.parent(of: "i1") == c

        // Same-batch duplicate replace + multi-hop + nulls
        // (Android duplicateReplacementAndMultiHop shape).
        let dupSeed = MacInventoryState(items: [
            a: [item("rep", a, "old"), item("hop", a, "Hop")],
        ])
        let r5 = P.mergeLiveBatch(
            state: dupSeed,
            index: MacInventoryParentIndex483.build(from: dupSeed),
            folders: [],
            items: [
                item("rep", a, "Apricot", crc: 10),
                item("hop", b, "HopMid"),
                item("rep", a, "banana", crc: 20),
                item("hop", c, "HopEnd", crc: 40),
                item(MacInventoryItem.nullUuid, a, "ghost"),
                item("orphan", MacInventoryItem.nullUuid, "ghost2"),
            ])
        out["duplicateAndMultiHop"] =
            names(r5, a) == ["banana"]
            && (r5.state.items[a] ?? []).first?.crc32 == 20
            && names(r5, b).isEmpty
            && names(r5, c) == ["HopEnd"]
            && r5.sortedFolderIds == [a, b, c]

        // replaceItemIds via index; replace-only call still
        // processes (Android early-return defect not copied).
        let r6 = P.mergeLiveBatch(
            state: r1.state, index: r1.index, folders: [],
            items: [], replaceItemIds: ["i4", "missing"])
        out["replaceOnlyProcesses"] =
            names(r6, a) == ["alpha", "delta"]
            && r6.event?.folderIds == [a]
            && r6.index.parent(of: "i4") == nil
            && r6.sortedFolderIds.isEmpty

        // Index-miss fallback: un-indexed item moved, not
        // duplicated (Android index-trust defect not copied).
        let r7 = P.mergeLiveBatch(
            state: seed, index: MacInventoryParentIndex483(),
            folders: [], items: [item("i1", b, "delta")])
        out["indexMissFallback"] = names(r7, a).isEmpty
            && names(r7, b) == ["delta", "Echo"]
            && r7.index.parent(of: "i1") == b

        // Folder merge preservation (type/parent/name/version).
        let folderSeed = MacInventoryState(folders: [
            a: MacInventoryFolder(id: a, parentId: "root",
                                  name: "Objects", typeDefault: 6,
                                  version: 9),
        ])
        let r8 = P.mergeLiveBatch(
            state: folderSeed,
            index: MacInventoryParentIndex483(),
            folders: [MacInventoryFolder(
                id: a, parentId: nil, name: "", typeDefault: -1,
                version: 0)],
            items: [])
        let kept = r8.state.folders[a]
        out["folderPreservation"] = kept?.name == "Objects"
            && kept?.typeDefault == 6 && kept?.version == 9
            && kept?.parentId == "root"
            && r8.event?.folderIds == [a, "root"]

        // Index maintenance ops (delete/purge/fetch/COF).
        var idx = MacInventoryParentIndex483.build(from: seed)
        idx.remove(itemId: "i1", ifIn: b)
        let guardKept = idx.parent(of: "i1") == a
        idx.removeContents(of: [a], in: seed)
        idx.record(folderId: c, itemIds: ["x", "y"])
        idx.remove(folderId: c, itemIds: ["x"])
        idx.replaceFetched(newItems: [b: [item("i9", b, "new")]],
                           in: seed)
        out["indexMaintenance"] = guardKept
            && idx.parent(of: "i1") == nil
            && idx.parent(of: "x") == nil
            && idx.parent(of: "y") == c
            && idx.parent(of: "i2") == nil
            && idx.parent(of: "i9") == b

        return out
    }
}

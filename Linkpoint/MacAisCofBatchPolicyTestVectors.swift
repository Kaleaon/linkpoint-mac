import Foundation

// Mirror cycle 480 pinned vectors: AISv3 batch links +
// bounded-parallel COF sync (Android PR #259, HEAD form
// bc68a81b; AisClientTest / InventoryRepositoryTest /
// InventoryMutationsSessionTest semantics). Pure
// Foundation; on this VM verified by the python mirror in
// docs/MIRROR-CYCLE-480.md (no Xcode — UNVERIFIED-ON-APPLE).

enum MacAisCofBatchPolicyTestVectors {
    static func pinnedVectors480() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias P = MacAisCofBatchPolicy
        func req(_ t: String, name: String = "n") -> P.LinkRequest {
            P.LinkRequest(targetId: t, name: name)
        }
        func item(_ id: String, _ type: Int,
                   assetId: String? = nil, invType: Int = 18,
                   flags: Int = 0) -> MacInventoryItem {
            MacInventoryItem(
                id: id, parentId: "cof", name: id, assetType: type,
                invType: invType, description: "d-\(id)",
                assetId: assetId, flags: flags)
        }

        // Chunking: 50/batch, sequential, empty = no POST.
        let many = (0..<123).map { req("t\($0)") }
        let chunked = P.chunks(many)
        out["chunkSizes"] = chunked.map { $0.count } == [50, 50, 23]
            && chunked[1][0].targetId == "t50"
            && P.chunks([]).isEmpty
            && P.chunks([req("a")]).count == 1
        out["requestDefaults"] = req("x").assetType == 24
            && req("x").invType == 18 && req("x").description == ""
            && P.maxLinksPerBatch == 50
            && P.defaultDeleteConcurrency == 6
        out["postPathAndTid"] =
            P.postPath(folderId: "cof", tid: "tid-1")
                == "category/cof?tid=tid-1"
            && P.contentTypeLlsdXml == "application/llsd+xml"
            && P.linkedIdIsUuid(
                "11111111-0000-4000-8000-000000000001")
            && !P.linkedIdIsUuid("not-a-uuid")
        out["unimplemented501"] = P.unimplementedStatus == 501
            && P.unimplementedMessage("FakeAis")
                == "createLinks not implemented by FakeAis"

        // Matching pass 1: target_id, case-insensitive,
        // out-of-order entries bind correctly.
        let reqs = [req("AAA"), req("bbb"), req("ccc")]
        let entries = [
            P.ParsedLinkEntry(linkId: "l2", targetId: "BBB"),
            P.ParsedLinkEntry(linkId: "l1", targetId: "aaa"),
            P.ParsedLinkEntry(linkId: "l3", targetId: nil),
        ]
        out["matchByTarget"] =
            P.matchLinkIds(requests: reqs, parsed: entries,
                           folderId: "cof")
                == ["l1", "l2", "l3"]
        // Positional fallback is pinned, not matching:
        // target-less entries bind by position/next-unused.
        out["matchPositional"] =
            P.matchLinkIds(
                requests: [req("a"), req("b")],
                parsed: [P.ParsedLinkEntry(linkId: "x",
                                           targetId: nil),
                         P.ParsedLinkEntry(linkId: "y",
                                           targetId: nil)],
                folderId: "cof") == ["x", "y"]
        // Invalid ids (folder/target/blank) become nil,
        // never the target id itself.
        out["matchRejectsInvalid"] =
            P.matchLinkIds(
                requests: [req("a"), req("b"), req("c")],
                parsed: [
                    P.ParsedLinkEntry(linkId: "cof", targetId: "a"),
                    P.ParsedLinkEntry(linkId: "b", targetId: "b"),
                    P.ParsedLinkEntry(linkId: "  ", targetId: "c"),
                ], folderId: "cof") == [nil, nil, nil]
        out["matchEmptyParsed"] =
            P.matchLinkIds(requests: [req("a"), req("b")],
                           parsed: [], folderId: "cof")
                == [nil, nil]
            && P.matchLinkIds(requests: [req("a")], parsed: [],
                              folderId: "cof",
                              rootIdFallback: "root-id")
                == ["root-id"]
            && P.matchLinkIds(requests: [req("a")], parsed: [],
                              folderId: "cof",
                              rootIdFallback: "a") == [nil]
            && P.matchLinkIds(requests: [], parsed: entries,
                              folderId: "cof").isEmpty

        // JSON _embedded.links: array + UUID-keyed map.
        let jsonArray = """
        {"_embedded":{"links":[
          {"item_id":"l1","target_id":"a"},
          {"id":"l2","linked_id":"b"},
          {"target_id":"orphan"}]}}
        """
        out["jsonArrayLinks"] =
            P.parseJsonLinkEntries(jsonArray) == [
                P.ParsedLinkEntry(linkId: "l1", targetId: "a"),
                P.ParsedLinkEntry(linkId: "l2", targetId: "b"),
            ]
        let jsonMap = """
        {"_embedded":{"links":{
          "l9":{"target_id":"a"},
          "l8":{"item_id":"lx","linked_id":"b"}}}}
        """
        out["jsonMapLinks"] =
            P.parseJsonLinkEntries(jsonMap) == [
                P.ParsedLinkEntry(linkId: "lx", targetId: "b"),
                P.ParsedLinkEntry(linkId: "l9", targetId: "a"),
            ]
            && P.parseJsonLinkEntries("{}").isEmpty
            && P.parseJsonLinkEntries("not json").isEmpty

        out["singleLinkVerdict"] =
            P.singleLinkVerdict(returned: "l1", folderId: "cof",
                                targetId: "a")
            && !P.singleLinkVerdict(returned: "A", folderId: "cof",
                                    targetId: "a")
            && !P.singleLinkVerdict(returned: nil, folderId: "cof",
                                    targetId: "a")
            && P.missingLinkIdMessage
                == "AIS link creation response did not include a new link ID"

        out["mergeVersionsMax"] =
            P.mergeVersions([["cof": 3, "f": 1], ["cof": 7],
                             ["cof": 5, "g": 2]])
                == ["cof": 7, "f": 1, "g": 2]
            && P.mergeVersions([]).isEmpty

        // Bounded-parallel deletes; UDP sequential; empty none.
        out["deleteRoutes"] =
            P.deleteRoute(itemCount: 0, aisAvailable: true) == .none
            && P.deleteRoute(itemCount: 13, aisAvailable: true)
                == .aisBoundedParallel(concurrency: 6)
            && P.deleteRoute(itemCount: 3, aisAvailable: true,
                             maxConcurrency: 0)
                == .aisBoundedParallel(concurrency: 1)
            && P.deleteRoute(itemCount: 3, aisAvailable: false)
                == .udpSequential

        // HEAD fallback table.
        out["fallbackTable"] =
            [400, 404, 405, 415, 501, 500, 503, 599]
                .allSatisfy { P.httpFallsBackToUdp($0) }
            && ![200, 401, 403, 409, 422]
                .contains(where: { P.httpFallsBackToUdp($0) })
            && P.fallbackOutcome(httpStatus: nil,
                                 capabilityUnavailable: true,
                                 ioFailure: false)
                == .udpAndDisableAis
            && P.fallbackOutcome(httpStatus: nil,
                                 capabilityUnavailable: false,
                                 ioFailure: true)
                == .udpAndDisableAis
            && P.fallbackOutcome(httpStatus: 403,
                                 capabilityUnavailable: false,
                                 ioFailure: false) == .rethrow
            && P.fallbackOutcome(httpStatus: nil,
                                 capabilityUnavailable: false,
                                 ioFailure: false) == .ais

        // COF stale set + pending batch (base folder last,
        // dedupe first-wins, invType rule).
        let cof = [item("l1", 24, assetId: "shirt"),
                   item("l2", 24, assetId: "pants"),
                   item("lf", 25, assetId: "oldOutfit"),
                   item("keep", 24, assetId: "hat")]
        out["staleLinkIds"] =
            P.staleLinkIds(cofItems: cof,
                           replacedItemIds: ["shirt"],
                           hasBaseOutfitFolder: true)
                == ["l1", "lf"]
            && P.staleLinkIds(cofItems: cof,
                              replacedItemIds: ["l2"],
                              hasBaseOutfitFolder: false) == ["l2"]
        let shirt = item("shirt", 5, invType: 18, flags: 4)
        let obj = item("obj", 6, invType: 6, flags: 0)
        let hat = item("hat", 5, invType: 18)
        let pending = P.pendingLinks(
            cofAfterStaleRemoval: [cof[3]],
            items: [(shirt, "shirt", 5), (obj, "obj", 6),
                    (shirt, "shirt", 5), (hat, "hat", 5)],
            baseOutfitFolder: (id: "outfit1", name: "Outfit"))
        out["pendingBatch"] = pending.count == 3
            && pending[0].request.assetType == 24
            && pending[0].request.invType == 18
            && pending[0].flags == 4
            && pending[1].request.invType == 6
            && pending[2].request.assetType == 25
            && pending[2].request.invType == 8
            && pending[2].request.description == ""
            && pending[2].targetId == "outfit1"

        // Created-id verdicts: refresh vs invalid vs add.
        out["createdVerdicts"] =
            P.createdLinkVerdict(returned: nil, targetId: "a",
                                 cofId: "cof") == .refreshCof
            && P.createdLinkVerdict(
                returned: P.nullUuid, targetId: "a", cofId: "cof")
                == .refreshCof
            && P.createdLinkVerdict(returned: "junk",
                                    targetId: "a", cofId: "cof")
                == .invalidUuid("junk")
            && P.createdLinkVerdict(
                returned: "11111111-0000-4000-8000-000000000001",
                targetId: "a", cofId: "cof")
                == .addLocal(
                    id: "11111111-0000-4000-8000-000000000001")
            && P.invalidCofLinkMessage("junk")
                == "Inventory service returned invalid COF link UUID: 'junk'"
        out["batchErrorRoutes"] =
            P.batchErrorRoute(isCancellation: true,
                              httpStatus: 500)
                == .rethrowCancellation
            && P.batchErrorRoute(isCancellation: false,
                                 httpStatus: 200) == .refreshOnly
            && P.batchErrorRoute(isCancellation: false,
                                 httpStatus: 503)
                == .staleAndReport
            && P.batchErrorRoute(isCancellation: false,
                                 httpStatus: nil)
                == .staleAndReport

        // Server-deletable vs local-only removal.
        let mixed = [item("l1", 24, assetId: "shirt"),
                     item("plain", 5),
                     item("self", 24, assetId: "self"),
                     item("lf", 25, assetId: "outfit")]
        let split = P.deletableLinkIds(
            cofItems: mixed,
            linkItemIds: ["l1", "plain", "self", "lf",
                          "missing", "l1"])
        out["deletableSplit"] = split.server == ["l1", "lf"]
            && split.localOnly == ["plain", "self", "missing"]

        // Wear fetch plan + detach syncCof gate.
        out["wearFetchPlans"] =
            P.wearFetchPlan(outfitLoaded: false, cofId: "cof",
                            outfitFolderId: "out", cofLoaded: false)
                == .bothTogether
            && P.wearFetchPlan(outfitLoaded: false, cofId: "out",
                               outfitFolderId: "out",
                               cofLoaded: false) == .outfitOnly
            && P.wearFetchPlan(outfitLoaded: true, cofId: "cof",
                               outfitFolderId: "out",
                               cofLoaded: false)
                == .cofOnlyBestEffort
            && P.wearFetchPlan(outfitLoaded: true, cofId: nil,
                               outfitFolderId: "out",
                               cofLoaded: false) == .none
            && !P.detachSyncsCof(fromReplaceOutfit: true)
            && P.detachSyncsCof(fromReplaceOutfit: false)

        out["roundTrips"] =
            P.roundTripsBefore(deletes: 12, links: 10) == 25
            && P.roundTripsAfter(deletes: 12, links: 10) == 4
            && P.roundTripsAfter(deletes: 0, links: 51) == 3
        return out
    }
}

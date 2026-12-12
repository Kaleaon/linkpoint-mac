import Foundation

// Mirror cycle 500 pinned vectors: PR #291 batched
// FetchInventoryDescendents2 + level-order BFS
// (defects not copied). Pure Foundation;
// UNVERIFIED-ON-APPLE.

enum MacInventoryBatchFetch500TestVectors {
    static func pinnedVectors500() -> [String: Bool] {
        var out: [String: Bool] = [:]
        typealias M = MacInventoryBatchFetch500
        func ids(_ n: Int) -> [String] { (0..<n).map { "f\($0)" } }

        // Constants / request shape.
        out["batchSize12"] = M.batchSize == 12
        out["capability"] = M.capability == "FetchInventoryDescendents2"
        out["sortOrder1"] = M.sortOrder == 1
        out["timeout60s"] = M.timeoutMs == 60_000
        out["capsWait3s"] = M.capsWaitMs == 3_000
        out["missingError"] = M.missingFolderError
            == "Inventory service did not return the requested folder."
        out["noCapError"] = M.noCapabilityError
            == "This region does not offer inventory fetching"
        out["httpError"] = M.httpError(status: 503)
            == "Inventory service answered HTTP 503"
        let plan = M.requestPlan(ids: ["a", "b"], ownerId: "me")
        out["requestEntry"] = plan.count == 1
            && plan[0][0].folderId == "a" && plan[0][0].ownerId == "me"
            && plan[0][0].fetchFolders && plan[0][0].fetchItems
            && plan[0][0].sortOrder == 1

        // Dedupe / chunking / post counts.
        out["dedupeOrder"] = M.uniqueIds(["b", "a", "b", "c", "a"])
            == ["b", "a", "c"]
        out["blankDropped"] = M.uniqueIds(["", "a", ""]) == ["a"]
            && M.droppedBlankCount(["", "a", ""]) == 2
        out["emptyNoOp"] = M.chunks([]).isEmpty
            && M.postCount(folderCount: 0) == 0
        out["chunk12"] = M.chunks(ids(12)).map(\.count) == [12]
        out["chunk13"] = M.chunks(ids(13)).map(\.count) == [12, 1]
        out["chunk50"] = M.chunks(ids(50)).map(\.count)
            == [12, 12, 12, 12, 2]
        out["postCount50"] = M.postCount(folderCount: 50) == 5
        out["worstCase12"] = M.worstCasePosts(folderCount: 12) == 12
        out["worstCase1"] = M.worstCasePosts(folderCount: 1) == 1

        // Chunk outcomes / fallback.
        out["complete"] = M.chunkOutcome(
            requested: ["a", "b"], returnedIds: ["b", "a"],
            requireAll: true) == .complete(returned: ["a", "b"])
        out["subsetRetry"] = M.chunkOutcome(
            requested: ["a", "b", "c"], returnedIds: ["a"],
            requireAll: true)
            == .retryIndividually(missing: ["b", "c"], returned: ["a"])
        out["singleMissingFails"] = M.chunkOutcome(
            requested: ["a"], returnedIds: [],
            requireAll: true)
            == .failedMissing(missing: ["a"], returned: [])
        out["retryStillMissingFails"] = M.chunkOutcome(
            requested: ["b"], returnedIds: ["x"],
            requireAll: true, isFallbackRetry: true)
            == .failedMissing(missing: ["b"], returned: [])
        out["bestEffortReports"] = M.chunkOutcome(
            requested: ["a", "b"], returnedIds: ["a"],
            requireAll: false)
            == .bestEffort(returned: ["a"], missing: ["b"])
        out["extraReturnedIgnored"] = M.chunkOutcome(
            requested: ["a"], returnedIds: ["a", "zzz"],
            requireAll: true) == .complete(returned: ["a"])

        // Loaded / known-id transitions (returned, not requested).
        out["loadedAfter"] = M.loadedAfter(
            loaded: ["a", "old"], returnedIds: ["b"],
            removedFolderIds: ["old"]) == ["a", "b"]
        out["knownIds"] = M.knownIds(
            returned: ["a"], childFolderIds: ["c", "a"],
            itemIds: ["i1", "c"]) == ["a", "c", "i1"]

        // Ensure decision.
        out["ensureAlreadyLoaded"] = M.ensureDecision(
            ids: ["a", "a"], loaded: ["a"], connected: false,
            hasCapability: false, capsLoading: false)
            == .alreadyLoaded
        out["ensureFetchUnloadedOnly"] = M.ensureDecision(
            ids: ["a", "b", "b"], loaded: ["a"], connected: true,
            hasCapability: true, capsLoading: false)
            == .fetch(ids: ["b"])
        out["ensureDisconnected"] = M.ensureDecision(
            ids: ["a"], loaded: [], connected: false,
            hasCapability: true, capsLoading: false)
            == .unavailable(reason: "not connected")
        out["ensureNoCap"] = M.ensureDecision(
            ids: ["a"], loaded: [], connected: true,
            hasCapability: false, capsLoading: false)
            == .unavailable(reason: M.noCapabilityError)
        out["ensureCapsPending"] = M.ensureDecision(
            ids: ["a"], loaded: [], connected: true,
            hasCapability: false, capsLoading: true)
            == .unavailable(
                reason: "capability pending (wait up to 3000 ms)")

        // BFS hydration: depth-3 tree, level order, waves.
        var children: [String: [String]] = ["root": ids(10)]
        for i in 0..<10 { children["f\(i)"] = ["g\(i)a", "g\(i)b"] }
        let waves = M.bfsWaves(root: "root", knownChildren: children,
                               loaded: ["root"],
                               includeDescendants: true)
        out["bfsOneWaveKnown"] = waves.count == 1
            && waves[0].expanded.first == "root"
            && waves[0].expanded.count == 31
        out["bfsLevelOrder"] = Array(waves[0].expanded[1...10]) == ids(10)
        out["bfsToFetchSkipsLoaded"] = waves[0].toFetch.count == 30
            && !waves[0].toFetch.contains("root")
        out["bfsPosts"] = M.wavePostCount(waves) == 3
        // 50-folder depth-3 shape: <= 5 POSTs, not 50.
        var big: [String: [String]] = ["r": (0..<7).map { "a\($0)" }]
        for i in 0..<7 {
            big["a\(i)"] = (0..<6).map { "b\(i)-\($0)" }
        }
        let bigWaves = M.bfsWaves(root: "r", knownChildren: big,
                                  loaded: [],
                                  includeDescendants: true)
        out["bfs50in5Posts"] = bigWaves[0].expanded.count == 50
            && M.wavePostCount(bigWaves) <= 5
        // Revealed children form the next frontier.
        let revealed = M.bfsWaves(
            root: "root", knownChildren: ["root": ["a"]],
            revealedChildren: ["a": ["deep"]], loaded: [],
            includeDescendants: true)
        out["bfsRevealedNextWave"] = revealed.count == 2
            && revealed[0].expanded == ["root", "a"]
            && revealed[1].expanded == ["deep"]
        // Cycle terminates, each folder expanded once.
        let cyclic = M.bfsWaves(
            root: "a", knownChildren: ["a": ["b"], "b": ["a", "b"]],
            loaded: [], includeDescendants: true)
        out["bfsCycle"] = cyclic.count == 1
            && cyclic[0].expanded == ["a", "b"]
        out["bfsNoDescendants"] = M.bfsWaves(
            root: "root", knownChildren: children, loaded: [],
            includeDescendants: false)
            == [M.Wave(expanded: ["root"], toFetch: ["root"])]
        out["bfsNoDescendantsLoaded"] = M.bfsWaves(
            root: "root", knownChildren: children, loaded: ["root"],
            includeDescendants: false)[0].toFetch.isEmpty

        // Wear-outfit batch plan + failure routing.
        out["wearBatched"] = M.wearFetchPlan(
            folderId: "outfit", cofId: "cof", loaded: [])
            == .batched(folderIds: ["outfit", "cof"])
        out["wearOutfitOnly"] = M.wearFetchPlan(
            folderId: "outfit", cofId: "cof", loaded: ["cof"])
            == .outfitOnly(folderId: "outfit")
        out["wearCofOnly"] = M.wearFetchPlan(
            folderId: "outfit", cofId: "cof", loaded: ["outfit"])
            == .cofOnlyBestEffort(cofId: "cof")
        out["wearNone"] = M.wearFetchPlan(
            folderId: "outfit", cofId: "outfit", loaded: ["outfit"])
            == .none
        out["wearNoCof"] = M.wearFetchPlan(
            folderId: "outfit", cofId: nil, loaded: [])
            == .outfitOnly(folderId: "outfit")
        out["wearFailureContinue"] = M.wearBatchFailure(
            folderId: "outfit", loadedAfterBatch: ["outfit"],
            retryError: nil) == .continueWithCofWarning
        out["wearFailureRetry"] = M.wearBatchFailure(
            folderId: "outfit", loadedAfterBatch: [],
            retryError: nil) == .retryOutfitAlone(folderId: "outfit")
        out["wearFailureFailed"] = M.wearBatchFailure(
            folderId: "outfit", loadedAfterBatch: [],
            retryError: "boom") == .failed(message: "boom")
        out["wearFailureDefaultMsg"] = M.wearBatchFailure(
            folderId: "outfit", loadedAfterBatch: [],
            retryError: "")
            == .failed(message: "Could not load outfit folder")

        // Outfit-screen plan.
        out["screenInitial"] = M.outfitScreenPlan(
            cofId: "cof", myOutfitsId: "mine", loaded: ["cof"])
            == ["mine"]
        out["screenRefreshAll"] = M.outfitScreenPlan(
            cofId: "cof", myOutfitsId: "mine", loaded: nil)
            == ["cof", "mine"]
        out["screenEmpty"] = M.outfitScreenPlan(
            cofId: nil, myOutfitsId: nil, loaded: nil).isEmpty
        out["screenDupCollapsed"] = M.outfitScreenPlan(
            cofId: "same", myOutfitsId: "same", loaded: nil)
            == ["same"]
        out["screenErrors"] = M.outfitScreenError(refresh: false)
            == "Could not load outfit folders."
            && M.outfitScreenError(refresh: true)
            == "Could not refresh outfit folders."

        // Multi-folder server answer / single-folder sim.
        out["serverMulti"] = M.serverAnswer(
            requested: ["a", "x", "b"], known: ["a", "b"]) == ["a", "b"]
        out["serverSingleFolderSim"] = M.serverAnswer(
            requested: ["a", "b", "c"], known: ["a", "b", "c"],
            maxPerResponse: 1) == ["a"]
        out["serverZeroCap"] = M.serverAnswer(
            requested: ["a"], known: ["a"], maxPerResponse: 0).isEmpty
        out["desktopSurface"] = M.desktopSurface.contains("Cmd-R")
            && M.desktopSurface.contains("multi-window")
        return out
    }
}

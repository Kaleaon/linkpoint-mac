import Foundation

// Mirror cycle 500 (macOS) — Android PR #291 "Batch
// FetchInventoryDescendents2 requests with level-order
// BFS" (merge 5bdff57c, head db416028, base d92d55df,
// 13 files +796/-217), read exactly via PAT gh.py
// (pulls/291 + pulls/291/files, GH_LIMIT=1000000).
// Origin semantics: INVENTORY_FETCH_BATCH_SIZE = 12;
// fetchInventoryFolders dedupes (order-preserving),
// chunks into <=12-folder FetchInventoryDescendents2
// POSTs (LLSD folders[] entries folder_id / owner_id =
// agent / fetch_folders / fetch_items / sort_order 1,
// application/llsd+xml, 60 s); fetchInventoryFolder is
// the single-folder wrapper; a batch response returning
// only a subset retries each omitted folder individually
// and throws "Inventory service did not return the
// requested folder." if still missing (single-folder
// chunk throws immediately); fetchInventoryFoldersBatch
// requireAll=true delegates to the strict path, false is
// best-effort chunked with no missing-folder failure;
// missing cap throws "This region does not offer
// inventory fetching", non-OK HTTP throws "Inventory
// service answered HTTP <status>"; returnedIds are the
// parsed folder keys, loaded/refreshedParents/recordKnown
// track returned (not requested) ids + child categories
// + items; one malformed record is skipped, never
// discards valid folders in the batch.
// ensureInventoryFoldersLoaded: dedupe, drop loaded,
// empty = true, disconnected / cap-missing = false,
// caps still loading waits up to 3 s, fetch failure =
// false, cancellation rethrows. hydrateSharedFolderPath
// (#RLV): level-order BFS waves over visible shared
// subfolders, unloaded wave members batch-ensured, then
// re-scan for newly revealed children as the next
// frontier (50-folder depth-3 tree in <= 5 POSTs).
// wearOutfitFolder: unloaded outfit + COF batch into
// 1 POST, COF error best-effort (continue if outfit
// loaded, else retry outfit alone, then Failed);
// outfit-screen COF + My Outfits fetch in 1 POST
// (loadedFolders nil = refresh all, set = skip loaded).
// LocalGridServer/MockGrid answer every requested folder
// (unknown omitted; MockGrid maxInventoryFoldersPer-
// Response simulates single-folder servers).
//
// Credited, not duplicated: MacInventory single-folder
// fetch + malformed-record resilience (cycle ~461/476
// FetchInventory2 batches of 50 for link targets),
// MacAisCofBatchPolicy (480, AISv3 batches of 50),
// MacInventorySessionAdapter fetchInventoryFolder call
// site. This file adds only the #291 gap: the 12-folder
// descendents batch planner, subset fallback, BFS
// hydration waves, and outfit/COF batch decisions.
//
// macOS translation (DIFFERENT PARAMETERS RULE): the
// planner is shared by every inventory/outfit window
// (multi-window: concurrent window requests coalesce
// through one deduped plan, per-window loaded state
// stays separate), Cmd-R refresh uses the refresh-all
// plan, menu-bar/context-menu outfit wear uses the
// wear plan; no phone waterfall, no iOS copy. Wire
// sending is base/session-owed; intents stop at the
// shell boundary. UNVERIFIED-ON-APPLE.

public enum MacInventoryBatchFetch500 {
    public static let batchSize = 12
    public static let capability = "FetchInventoryDescendents2"
    public static let sortOrder = 1
    public static let timeoutMs = 60_000
    public static let capsWaitMs = 3_000
    public static let missingFolderError =
        "Inventory service did not return the requested folder."
    public static let noCapabilityError =
        "This region does not offer inventory fetching"

    public static func httpError(status: Int) -> String {
        "Inventory service answered HTTP \(status)"
    }

    /// Order-preserving dedupe (Android distinct()).
    /// Blank ids are dropped: Android would send them and
    /// fail the whole batch on the missing-folder throw;
    /// a blank id can never be returned, so it is a
    /// caller bug surfaced by `droppedBlankIds`, not a
    /// wire request (defect not copied).
    public static func uniqueIds(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    public static func droppedBlankCount(_ ids: [String]) -> Int {
        ids.filter { $0.isEmpty }.count
    }

    /// Bounded chunks of at most `batchSize`; empty input
    /// is an explicit no-op plan (Android returns before
    /// the connected/cap checks — kept, but named so a
    /// no-op is never mistaken for a fetched folder).
    public static func chunks(_ ids: [String],
                              size: Int = batchSize) -> [[String]] {
        let unique = uniqueIds(ids)
        let bound = max(size, 1)
        return stride(from: 0, to: unique.count, by: bound).map {
            Array(unique[$0..<min($0 + bound, unique.count)])
        }
    }

    public static func postCount(folderCount: Int) -> Int {
        folderCount <= 0 ? 0
            : (folderCount + batchSize - 1) / batchSize
    }

    /// One LLSD folders[] entry, field-for-field.
    public struct FolderRequest: Equatable {
        public let folderId: String
        public let ownerId: String
        public let fetchFolders = true
        public let fetchItems = true
        public let sortOrder = MacInventoryBatchFetch500.sortOrder
        public init(folderId: String, ownerId: String) {
            self.folderId = folderId
            self.ownerId = ownerId
        }
    }

    public static func requestPlan(ids: [String], ownerId: String)
        -> [[FolderRequest]] {
        chunks(ids).map { chunk in
            chunk.map { FolderRequest(folderId: $0, ownerId: ownerId) }
        }
    }

    // MARK: - Response / fallback decision

    public enum ChunkOutcome: Equatable {
        /// Every requested folder returned.
        case complete(returned: [String])
        /// Subset returned from a multi-folder chunk:
        /// retry each omitted folder individually, in
        /// request order (single-folder-server fallback).
        case retryIndividually(missing: [String], returned: [String])
        /// Single-folder chunk (or a fallback retry) still
        /// missing its folder: strict path throws.
        case failedMissing(missing: [String], returned: [String])
        /// Best-effort path: missing folders are reported,
        /// never silently dropped (Android discarded them
        /// without a trace — defect not copied).
        case bestEffort(returned: [String], missing: [String])
    }

    public static func chunkOutcome(requested: [String],
                                    returnedIds: Set<String>,
                                    requireAll: Bool,
                                    isFallbackRetry: Bool = false)
        -> ChunkOutcome {
        let unique = uniqueIds(requested)
        let returned = unique.filter { returnedIds.contains($0) }
        let missing = unique.filter { !returnedIds.contains($0) }
        if missing.isEmpty { return .complete(returned: returned) }
        if !requireAll {
            return .bestEffort(returned: returned, missing: missing)
        }
        if unique.count == 1 || isFallbackRetry {
            return .failedMissing(missing: missing, returned: returned)
        }
        return .retryIndividually(missing: missing, returned: returned)
    }

    /// Worst-case POSTs for one strict fetch: batched
    /// chunks plus one individual retry per omitted
    /// folder (a 1-folder-per-response server turns a
    /// 12-chunk into 1 + 11 POSTs, never unbounded).
    public static func worstCasePosts(folderCount: Int) -> Int {
        let n = max(folderCount, 0)
        return postCount(folderCount: n) + max(n - postCount(folderCount: n), 0)
    }

    /// Loaded-set transition: only returned folders become
    /// loaded / refreshed parents; removed child folders
    /// drop out (Android returnedIds, not requested ids).
    public static func loadedAfter(loaded: Set<String>,
                                   returnedIds: Set<String>,
                                   removedFolderIds: Set<String>)
        -> Set<String> {
        loaded.subtracting(removedFolderIds).union(returnedIds)
    }

    /// recordKnownInventoryIds input: returned folders +
    /// child categories + items, deduped, request order
    /// first. Missing requested ids are NOT recorded.
    public static func knownIds(returned: [String],
                                childFolderIds: [String],
                                itemIds: [String]) -> [String] {
        uniqueIds(returned + childFolderIds + itemIds)
    }

    // MARK: - ensureInventoryFoldersLoaded decision

    public enum EnsureDecision: Equatable {
        case alreadyLoaded
        case fetch(ids: [String])
        case unavailable(reason: String)
    }

    public static func ensureDecision(ids: [String],
                                      loaded: Set<String>,
                                      connected: Bool,
                                      hasCapability: Bool,
                                      capsLoading: Bool) -> EnsureDecision {
        let unloaded = uniqueIds(ids).filter { !loaded.contains($0) }
        if unloaded.isEmpty { return .alreadyLoaded }
        if !connected {
            return .unavailable(reason: "not connected")
        }
        if !hasCapability {
            // Android waits up to capsWaitMs only while the
            // caps job is active, then re-checks; the plan
            // names the wait instead of hiding it.
            return .unavailable(
                reason: capsLoading
                    ? "capability pending (wait up to \(capsWaitMs) ms)"
                    : noCapabilityError)
        }
        return .fetch(ids: unloaded)
    }

    // MARK: - Level-order BFS hydration (#RLV)

    /// One BFS wave: folders expanded this wave (level
    /// order) and the unloaded subset to batch-ensure.
    public struct Wave: Equatable {
        public let expanded: [String]
        public let toFetch: [String]
    }

    /// Pure BFS over a known-children map. `revealed`
    /// models children only visible after a wave's fetch
    /// lands (Android re-scans updated inventory): they
    /// form the next frontier, never the current wave.
    /// Cycles terminate via the discovered set; every
    /// folder is expanded at most once. Hydration
    /// completeness is explicit — Android discarded
    /// ensure's false and reported success (not copied):
    /// callers compare `fetched` against wave toFetch.
    public static func bfsWaves(root: String,
                                knownChildren: [String: [String]],
                                revealedChildren: [String: [String]] = [:],
                                loaded: Set<String>,
                                includeDescendants: Bool) -> [Wave] {
        if !includeDescendants {
            return [Wave(expanded: [root],
                         toFetch: loaded.contains(root) ? [] : [root])]
        }
        var discovered: Set<String> = [root]
        var expanded = Set<String>()
        var frontier = [root]
        var waves: [Wave] = []
        while !frontier.isEmpty {
            var wave: [String] = []
            var queue = frontier
            var head = 0
            while head < queue.count {
                let id = queue[head]; head += 1
                if !expanded.insert(id).inserted { continue }
                wave.append(id)
                for child in knownChildren[id] ?? []
                where discovered.insert(child).inserted {
                    queue.append(child)
                }
            }
            waves.append(Wave(
                expanded: wave,
                toFetch: wave.filter { !loaded.contains($0) }))
            var next: [String] = []
            for id in wave {
                for child in revealedChildren[id] ?? []
                where discovered.insert(child).inserted {
                    next.append(child)
                }
            }
            frontier = next
        }
        return waves
    }

    /// POSTs a wave plan costs on a batching server.
    public static func wavePostCount(_ waves: [Wave]) -> Int {
        waves.reduce(0) { $0 + postCount(folderCount: $1.toFetch.count) }
    }

    // MARK: - Outfit batch decisions

    public enum WearFetchPlan: Equatable {
        case none
        case outfitOnly(folderId: String)
        /// COF only, best-effort: failure is a warning the
        /// caller surfaces, not silently ignored (Android
        /// discarded ensureCofLoaded's result).
        case cofOnlyBestEffort(cofId: String)
        /// One POST for both, outfit first (Android order).
        case batched(folderIds: [String])
    }

    public static func wearFetchPlan(folderId: String,
                                     cofId: String?,
                                     loaded: Set<String>)
        -> WearFetchPlan {
        let needOutfit = !loaded.contains(folderId)
        let needCof = cofId.map {
            $0 != folderId && !loaded.contains($0)
        } ?? false
        switch (needOutfit, needCof) {
        case (true, true): return .batched(folderIds: [folderId, cofId!])
        case (true, false): return .outfitOnly(folderId: folderId)
        case (false, true): return .cofOnlyBestEffort(cofId: cofId!)
        case (false, false): return .none
        }
    }

    public enum WearBatchFailure: Equatable {
        /// Outfit landed despite the batch error (COF side
        /// failed): continue wearing, warn about COF.
        case continueWithCofWarning
        /// Outfit not loaded: retry it alone so a COF
        /// error never blocks wearing.
        case retryOutfitAlone(folderId: String)
        case failed(message: String)
    }

    public static func wearBatchFailure(folderId: String,
                                        loadedAfterBatch: Set<String>,
                                        retryError: String?) -> WearBatchFailure {
        if loadedAfterBatch.contains(folderId) {
            return .continueWithCofWarning
        }
        if let retryError {
            return .failed(message: retryError.isEmpty
                ? "Could not load outfit folder" : retryError)
        }
        return .retryOutfitAlone(folderId: folderId)
    }

    /// Outfit-screen plan: COF then My Outfits, one POST.
    /// `loaded == nil` refreshes all non-null folders
    /// (Cmd-R); a set skips loaded ones (initial load).
    /// Duplicate COF/My-Outfits ids collapse here rather
    /// than relying on downstream dedupe (not copied).
    /// Empty plan = no fetch, no error.
    public static func outfitScreenPlan(cofId: String?,
                                        myOutfitsId: String?,
                                        loaded: Set<String>?) -> [String] {
        uniqueIds([cofId, myOutfitsId].compactMap { $0 }
            .filter { loaded?.contains($0) != true })
    }

    public static func outfitScreenError(refresh: Bool) -> String {
        refresh ? "Could not refresh outfit folders."
                : "Could not load outfit folders."
    }

    // MARK: - Multi-folder server answer (mock/local grid)

    /// Server-side answer plan: every requested folder the
    /// server knows, in request order, capped at
    /// `maxPerResponse` (1 simulates a single-folder
    /// OpenSim region; unknown folders are omitted, which
    /// is what drives the client fallback).
    public static func serverAnswer(requested: [String],
                                    known: Set<String>,
                                    maxPerResponse: Int = Int.max)
        -> [String] {
        Array(uniqueIds(requested).filter { known.contains($0) }
            .prefix(max(maxPerResponse, 0)))
    }

    /// Desktop surface: one coalesced plan serves all
    /// inventory windows; refresh is menu-bar Cmd-R,
    /// outfit wear is context-menu/menu-bar, per-window
    /// loaded state is never merged across windows.
    public static let desktopSurface =
        "coalesced multi-window batch plan; Cmd-R refresh-all; "
        + "menu-bar/context-menu outfit wear; per-window loaded state"
}

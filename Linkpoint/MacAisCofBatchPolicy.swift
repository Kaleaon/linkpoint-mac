import Foundation

// MARK: - AISv3 batch links + bounded-parallel COF sync (480)
//
// Android PR #259 "Batch AISv3 link creation and
// bounded-parallel COF sync" (merge
// d92d55df7a0a33e9bc695bebff4e8322c852df00, feature
// 43d196df; HEAD form read at Android main
// bc68a81bfa829d4cb06cd6b3ecc72247fec2cce3, where later
// bursts extracted CofSyncCoordinator, added the
// *WithVersions variants carrying AIS folder versions, and
// broadened repository fallback — all mirrored here as the
// HEAD contract, credited as post-259 refinements).
// Outfit-switch round trips drop from serial 2+D+N+1 to
// 1+ceil(D/6)+1; UDP fallback stays strictly sequential;
// wearOutfitFolder no longer spawns duplicate background
// COF-delete work per detached attachment.
//
// macOS translation, desktop parameters only (never an iOS
// copy): the same batching/concurrency contract behind the
// outfit window and menu-bar Wear/Replace commands —
// multi-window, mouse/keyboard, Return confirms, Escape
// cancels; no sheet/touch semantics. Transport (AIS POST,
// UDP LinkInventoryItem/DeleteInventoryItem, folder fetch,
// bake request) is base-owned (U-67); this file is the pure
// shell policy those verbs must satisfy. LLSD-XML bodies
// arrive pre-parsed as entries (base LLSD parser, cycle 453
// hardening); JSON bodies parse here.
//
// Credited prior macOS, not re-landed: cycle 420 wearable
// resolution / COF replace sweep, 422 AgentWearablesUpdate
// + single createLink plan + detach decision, 423 COF
// foundation (cofAddPlan — superseded below where HEAD
// dedupes pending targets and batches), 461 inventory
// metadata, 473 sharing guards, 479 shape-save COF link.
//
// Defects / sharp edges in the Android delta, noted:
//  * Positional fallback can bind a created id to the wrong
//    request when the server returns target-less entries
//    out of order; kept (HEAD behaviour) but pinned in
//    vectors so a host cannot mistake it for matching.
//  * A chunk that fails after earlier chunks succeeded
//    leaves those links created server-side with no local
//    entries; HEAD marks COF stale + refreshes. Policy
//    names that outcome (.partialBatch) explicitly.
//  * deleteItems result order is input order (awaitAll),
//    but completion order is not; hosts must not infer
//    per-item timing from position.
//  * HEAD fallback disables AIS for the session on ANY
//    capability/HTTP-fallback/IOException (aisDisabled,
//    resetAisFallback re-arms) — broader than PR #259's
//    per-call 405/501 fallback. Pinned as HEAD form.

enum MacAisCofBatchPolicy {
    static let maxLinksPerBatch = 50
    static let defaultDeleteConcurrency = 6
    static let atLink = 24
    static let atLinkFolder = 25
    static let contentTypeLlsdXml = "application/llsd+xml"
    static let nullUuid = "00000000-0000-0000-0000-000000000000"

    // MARK: Link requests (AisLinkRequest)

    struct LinkRequest: Equatable {
        var targetId: String
        var assetType: Int = 24
        var invType: Int = 18
        var name: String
        var description: String = ""
    }

    /// One POST per chunk of at most `maxLinksPerBatch`,
    /// chunks sent sequentially in request order; empty
    /// input sends nothing and returns empty (no POST).
    static func chunks(_ links: [LinkRequest],
                       maxPerBatch: Int = maxLinksPerBatch)
        -> [[LinkRequest]] {
        let size = max(maxPerBatch, 1)
        guard !links.isEmpty else { return [] }
        return stride(from: 0, to: links.count, by: size).map {
            Array(links[$0..<min($0 + size, links.count)])
        }
    }

    /// `POST {base}/category/{folderId}?tid={uuid}` with an
    /// LLSD-XML body `{"links":[{linked_id,type,inv_type,
    /// name,desc}]}`; linked_id is a UUID when it parses,
    /// else the raw string (parseUuidOrString).
    static func postPath(folderId: String, tid: String) -> String {
        "category/\(folderId)?tid=\(tid)"
    }
    static func linkedIdIsUuid(_ targetId: String) -> Bool {
        UUID(uuidString: targetId) != nil
    }

    /// Default AisOperations.createLinks throws capability
    /// 501 ("createLinks not implemented by <class>") so old
    /// test doubles keep compiling; the repository then
    /// falls back to sequential UDP linkItem per request,
    /// notifying folder-mutated after each.
    static let unimplementedStatus = 501
    static func unimplementedMessage(_ typeName: String) -> String {
        "createLinks not implemented by \(typeName)"
    }

    // MARK: Response link-id extraction

    struct ParsedLinkEntry: Equatable {
        var linkId: String
        var targetId: String?
    }

    static func isValidLinkId(_ candidate: String?,
                              folderId: String,
                              targetId: String) -> Bool {
        guard let candidate, !candidate.trimmingCharacters(
            in: .whitespaces).isEmpty else { return false }
        return candidate.lowercased() != folderId.lowercased()
            && candidate.lowercased() != targetId.lowercased()
    }

    /// HEAD matching: pass 1 by target_id/linked_id
    /// (case-insensitive, each entry used once); pass 2
    /// positional (same index if unused) else next unused;
    /// never the request target id, never the folder id.
    /// Blank body / no entries: all nil, except a single
    /// request may take a root-level id (extractId fallback).
    static func matchLinkIds(requests: [LinkRequest],
                             parsed: [ParsedLinkEntry],
                             folderId: String,
                             rootIdFallback: String? = nil)
        -> [String?] {
        if requests.isEmpty { return [] }
        if parsed.isEmpty {
            if requests.count == 1 {
                let ok = isValidLinkId(rootIdFallback,
                                       folderId: folderId,
                                       targetId: requests[0].targetId)
                return [ok ? rootIdFallback : nil]
            }
            return Array(repeating: nil, count: requests.count)
        }
        var used = Array(repeating: false, count: parsed.count)
        var matched: [String?] =
            Array(repeating: nil, count: requests.count)
        for i in requests.indices {
            let wanted = requests[i].targetId.lowercased()
            if let idx = parsed.indices.first(where: {
                !used[$0]
                    && parsed[$0].targetId?.lowercased() == wanted
            }) {
                used[idx] = true
                matched[i] = isValidLinkId(
                    parsed[idx].linkId, folderId: folderId,
                    targetId: requests[i].targetId)
                    ? parsed[idx].linkId : nil
            }
        }
        for i in requests.indices where matched[i] == nil {
            let idx: Int?
            if i < parsed.count && !used[i] {
                idx = i
            } else {
                idx = parsed.indices.first(where: { !used[$0] })
            }
            if let idx {
                used[idx] = true
                matched[i] = isValidLinkId(
                    parsed[idx].linkId, folderId: folderId,
                    targetId: requests[i].targetId)
                    ? parsed[idx].linkId : nil
            }
        }
        return matched
    }

    /// JSON `_embedded.links`: array form, or UUID-keyed
    /// object map (HAL/AISv3). linkId = item_id, else id,
    /// else (map form) the key; target = target_id, else
    /// linked_id. Empty strings count as absent.
    static func parseJsonLinkEntries(_ body: String)
        -> [ParsedLinkEntry] {
        guard let data = body.data(using: .utf8),
              let root = (try? JSONSerialization
                .jsonObject(with: data)) as? [String: Any],
              let embedded = root["_embedded"] as? [String: Any],
              let links = embedded["links"] else { return [] }
        func entry(_ obj: [String: Any],
                   key: String?) -> ParsedLinkEntry? {
            func field(_ names: [String]) -> String? {
                for n in names {
                    if let v = obj[n] as? String, !v.isEmpty {
                        return v
                    }
                }
                return nil
            }
            guard let linkId = field(["item_id", "id"])
                ?? key.flatMap({ $0.isEmpty ? nil : $0 })
            else { return nil }
            return ParsedLinkEntry(
                linkId: linkId,
                targetId: field(["target_id", "linked_id"]))
        }
        if let array = links as? [[String: Any]] {
            return array.compactMap { entry($0, key: nil) }
        }
        if let map = links as? [String: Any] {
            // JSON object order is not preserved by
            // Foundation; sort keys for determinism (Android
            // keeps document order — noted divergence, only
            // affects target-less positional fallback).
            return map.keys.sorted().compactMap { key in
                (map[key] as? [String: Any])
                    .flatMap { entry($0, key: key) }
            }
        }
        return []
    }

    /// Single createLink (HEAD): a blank / target-equal /
    /// folder-equal returned id is an HTTP error, not a
    /// silent success: "AIS link creation response did not
    /// include a new link ID" with the response status.
    static func singleLinkVerdict(returned: String?,
                                  folderId: String,
                                  targetId: String) -> Bool {
        isValidLinkId(returned, folderId: folderId,
                      targetId: targetId)
    }
    static let missingLinkIdMessage =
        "AIS link creation response did not include a new link ID"

    // MARK: Folder versions (post-259 WithVersions)

    /// Merge `_categories_versions` /
    /// `_updated_category_versions` across chunks/deletes:
    /// per folder keep the maximum version seen.
    static func mergeVersions(
        _ maps: [[String: Int]]) -> [String: Int] {
        var out: [String: Int] = [:]
        for map in maps {
            for (id, ver) in map where ver > (out[id] ?? Int.min) {
                out[id] = ver
            }
        }
        return out
    }

    // MARK: Bounded-parallel deletes

    /// AIS deletes run under a semaphore of
    /// max(1, maxConcurrency) (default 6), results in input
    /// order; UDP fallback deletes strictly sequentially,
    /// notifying folder-mutated after each success when a
    /// parent folder is known. Empty input: empty, no calls.
    static func deleteConcurrency(_ requested: Int) -> Int {
        max(requested, 1)
    }
    enum DeleteRoute: Equatable {
        case aisBoundedParallel(concurrency: Int)
        case udpSequential
        case none
    }
    static func deleteRoute(itemCount: Int, aisAvailable: Bool,
                            maxConcurrency: Int
                                = defaultDeleteConcurrency)
        -> DeleteRoute {
        if itemCount == 0 { return .none }
        return aisAvailable
            ? .aisBoundedParallel(
                concurrency: deleteConcurrency(maxConcurrency))
            : .udpSequential
    }

    // MARK: Repository fallback (HEAD form)

    /// withFallback: no AIS client, or AIS disabled earlier
    /// this session, goes straight to UDP. Capability
    /// exception, HTTP 400/404/405/415/501/5xx, or
    /// IOException disables AIS (aisDisabled) and runs the
    /// UDP call; other HTTP statuses rethrow.
    /// resetAisFallback() re-arms AIS.
    static func httpFallsBackToUdp(_ status: Int) -> Bool {
        [400, 404, 405, 415, 501].contains(status)
            || (500...599).contains(status)
    }
    enum FallbackOutcome: Equatable {
        case ais
        case udpAndDisableAis
        case rethrow
    }
    static func fallbackOutcome(httpStatus: Int?,
                                capabilityUnavailable: Bool,
                                ioFailure: Bool) -> FallbackOutcome {
        if capabilityUnavailable || ioFailure {
            return .udpAndDisableAis
        }
        guard let httpStatus else { return .ais }
        return httpFallsBackToUdp(httpStatus)
            ? .udpAndDisableAis : .rethrow
    }

    // MARK: COF sync planning (CofSyncCoordinator, HEAD)

    /// syncAddItems stale set: COF entries matching a
    /// replaced id (entry id, or AT_LINK target), plus —
    /// when a base outfit folder is given — every
    /// AT_LINK_FOLDER entry; distinct, COF order, removed
    /// (bounded-parallel delete) before creating.
    static func staleLinkIds(cofItems: [MacInventoryItem],
                             replacedItemIds: Set<String>,
                             hasBaseOutfitFolder: Bool) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for entry in cofItems {
            let replaced = replacedItemIds.contains(entry.id)
                || (entry.assetType == atLink
                    && entry.assetId.map {
                        replacedItemIds.contains($0) } == true)
            let oldFolder = hasBaseOutfitFolder
                && entry.assetType == atLinkFolder
            if (replaced || oldFolder) && seen.insert(entry.id).inserted {
                out.append(entry.id)
            }
        }
        return out
    }

    struct PendingLink: Equatable {
        var request: LinkRequest
        var targetId: String
        var flags: Int
    }

    /// Pending links: skip targets already in COF (entry id
    /// or AT_LINK target, read AFTER stale removal) and
    /// dedupe within the batch (first wins — HEAD
    /// existingTargetIds.add). invType 18 when the
    /// effective type is clothing (5) or body part (13),
    /// else the resolved item's invType. The base outfit
    /// folder link (AT_LINK_FOLDER, invType 8, empty desc,
    /// flags 0) is appended last, in the same batch.
    /// `resolved`/`targetId`/`effectiveType` come from the
    /// credited cycle-420/423 resolution helpers.
    static func pendingLinks(
        cofAfterStaleRemoval: [MacInventoryItem],
        items: [(resolved: MacInventoryItem, targetId: String,
                 effectiveType: Int)],
        baseOutfitFolder: (id: String, name: String)?)
        -> [PendingLink] {
        var existing = Set<String>()
        for entry in cofAfterStaleRemoval {
            existing.insert(entry.id)
            if entry.assetType == atLink, let a = entry.assetId {
                existing.insert(a)
            }
        }
        var out: [PendingLink] = []
        for item in items {
            guard existing.insert(item.targetId).inserted else {
                continue
            }
            let invType = (item.effectiveType == 5
                || item.effectiveType == 13)
                ? 18 : item.resolved.invType
            out.append(PendingLink(
                request: LinkRequest(
                    targetId: item.targetId, assetType: atLink,
                    invType: invType, name: item.resolved.name,
                    description: item.resolved.description),
                targetId: item.targetId,
                flags: item.resolved.flags))
        }
        if let folder = baseOutfitFolder {
            out.append(PendingLink(
                request: LinkRequest(
                    targetId: folder.id, assetType: atLinkFolder,
                    invType: 8, name: folder.name, description: ""),
                targetId: folder.id, flags: 0))
        }
        return out
    }

    /// Per returned id in syncAddItems: blank, null UUID,
    /// target-equal or COF-equal means the server created
    /// it without telling us — refresh COF, add nothing
    /// locally, never fabricate a UUID. Unparseable is a
    /// hard failure ("Inventory service returned invalid
    /// COF link UUID: '<id>'", COF marked stale, sync
    /// failure reported). Valid ids append local entries
    /// (parent COF, request name/type/invType/desc,
    /// assetId = target, pending flags), deduped by id.
    enum CreatedLinkVerdict: Equatable {
        case addLocal(id: String)
        case refreshCof
        case invalidUuid(String)
    }
    static func createdLinkVerdict(returned: String?,
                                   targetId: String,
                                   cofId: String)
        -> CreatedLinkVerdict {
        let trimmed = (returned ?? "")
            .trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .refreshCof }
        guard UUID(uuidString: trimmed) != nil else {
            return .invalidUuid(trimmed)
        }
        let lower = trimmed.lowercased()
        if lower == nullUuid || lower == targetId.lowercased()
            || lower == cofId.lowercased() {
            return .refreshCof
        }
        return .addLocal(id: trimmed)
    }
    static func invalidCofLinkMessage(_ id: String) -> String {
        "Inventory service returned invalid COF link UUID: '\(id)'"
    }
    static let createFailureMessage =
        "Failed to save Current Outfit Folder link on server"
    static let deleteFailureMessage =
        "Failed to delete Current Outfit Folder link on server"

    /// Batch create error routing: cancellation rethrows;
    /// an AisHttpException with a 2xx status (response
    /// carried no usable ids) triggers COF refresh only;
    /// any other error marks COF stale + reports
    /// createFailureMessage. Earlier chunks may already
    /// have created links — that is .partialBatch, and the
    /// refresh/stale marking is how HEAD reconciles.
    enum BatchErrorRoute: Equatable {
        case rethrowCancellation
        case refreshOnly
        case staleAndReport
    }
    static func batchErrorRoute(isCancellation: Bool,
                                httpStatus: Int?) -> BatchErrorRoute {
        if isCancellation { return .rethrowCancellation }
        if let httpStatus, (200...299).contains(httpStatus) {
            return .refreshOnly
        }
        return .staleAndReport
    }

    /// removeLinksByIds: only true links (isLink, assetId
    /// present, id != assetId) go to the server delete;
    /// everything else (missing, non-link, self-link) is
    /// removed locally only. Server false/exception keeps
    /// that entry locally, marks COF stale, reports
    /// deleteFailureMessage. Ids are deduped, order kept.
    static func deletableLinkIds(cofItems: [MacInventoryItem],
                                 linkItemIds: [String])
        -> (server: [String], localOnly: [String]) {
        let byId = Dictionary(
            cofItems.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var server: [String] = []
        var localOnly: [String] = []
        for id in linkItemIds where seen.insert(id).inserted {
            if let e = byId[id], e.isLink,
               let a = e.assetId, e.id != a {
                server.append(id)
            } else {
                localOnly.append(id)
            }
        }
        return (server, localOnly)
    }

    // MARK: wearOutfitFolder fetch + detach (PR #259 core)

    /// Folder prefetch plan: outfit and COF both unloaded
    /// and distinct -> fetch both together (HEAD
    /// fetchInventoryFolders batch; PR #259 used concurrent
    /// async). If that fails and the outfit still is not
    /// loaded, retry the outfit alone; a COF-only failure
    /// never blocks wearing. Only outfit unloaded -> fetch
    /// it, failure is fatal. Only COF unloaded -> ensure
    /// via the coordinator (best-effort).
    enum WearFetchPlan: Equatable {
        case none
        case bothTogether
        case outfitOnly
        case cofOnlyBestEffort
    }
    static func wearFetchPlan(outfitLoaded: Bool,
                              cofId: String?,
                              outfitFolderId: String,
                              cofLoaded: Bool) -> WearFetchPlan {
        let needOutfit = !outfitLoaded
        let needCof = cofId != nil && cofId != outfitFolderId
            && !cofLoaded
        switch (needOutfit, needCof) {
        case (true, true): return .bothTogether
        case (true, false): return .outfitOnly
        case (false, true): return .cofOnlyBestEffort
        case (false, false): return .none
        }
    }

    /// detachInventoryItem(syncCof:): public detach syncs
    /// COF (removeLinksMatching {itemId, targetId} +
    /// appearance sync, async). Replace-outfit detach
    /// passes syncCof=false — the outfit flow removes the
    /// stale COF links itself in one bounded-parallel
    /// batch, so no duplicate delete work contends on the
    /// COF mutex. Stale id is recorded only on detach
    /// success.
    static func detachSyncsCof(fromReplaceOutfit: Bool) -> Bool {
        !fromReplaceOutfit
    }

    /// Round-trip estimate from the PR summary: before
    /// 2+D+N+1 serial; after 1+ceil(D/6)+1 (one batched
    /// create POST per 50 links at HEAD chunking).
    static func roundTripsBefore(deletes d: Int, links n: Int)
        -> Int { 2 + d + n + 1 }
    static func roundTripsAfter(deletes d: Int, links n: Int)
        -> Int {
        let deleteWaves = (d + defaultDeleteConcurrency - 1)
            / defaultDeleteConcurrency
        let createPosts = n == 0 ? 0
            : (n + maxLinksPerBatch - 1) / maxLinksPerBatch
        return 1 + deleteWaves + createPosts
    }
}

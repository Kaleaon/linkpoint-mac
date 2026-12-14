// Linkpoint for macOS — wearable UDP persistence (mirror cycle 566).
//
// Origin: Android PR #537 (merge b66738fd) "Unify wearable save
// flows onto acknowledged UDP persistence pipeline" — 10 files,
// ViewerSession.kt +512/-471 plus WearableUdpPersistenceTest.
// Every wearable save (saveAndSyncShape, saveWornShape,
// saveWornShapeAs, saveWearableInPlace, saveWearableAsCopy,
// uploadWearableAsset) now runs one acknowledged pipeline:
// CreateInventoryItem -> AssetUploadRequest (+ outbound Xfer for
// payloads over 1000 bytes) -> UpdateInventoryItem ->
// UpdateCreateInventoryItem / BulkUpdateInventory confirmation,
// with a bounded folder-refresh fallback. No wearable copy is
// routed to NewFileAgentInventory, and no synthetic UUID /
// transaction-id item is fabricated on timeout.
//
// Translation into macOS parameters, never an iOS/Android copy:
// mouse + keyboard (Save / Save As… are menu-bar commands with
// Command-S / Shift-Command-S equivalents; Return confirms the
// name sheet, Escape cancels without sending anything),
// multi-window resizable desktop UI (the save sheet attaches to
// the owning window, so a second window editing another wearable
// runs its own pipeline instance — pending registries are
// per-session, never global), menu bar (the same commands stay
// reachable when the editor window is not key, disabled while a
// save is in flight), macOS sandbox / file access (the asset
// disk cache lives in the app container's Caches directory; no
// user-selected file is read or written by a wearable save, so
// no security-scoped bookmark is involved). No touch targets,
// no bottom sheet, no safe areas, no Android shell code.
//
// Contract mirrored at policy level:
//  * Create step: exact wearableType code, assetType 13 (body
//    part) / 5 (clothing), invType 18, target folder = explicit
//    folder, else Body Parts / Clothing (typeDefault 5) folder,
//    else inventory root, else a retryable failure. Awaiting the
//    creation reply is bounded (1500 ms), then folder-refresh
//    polling (4 attempts, 450 ms then 600 ms) looks for a new
//    item; timeout or a NULL_UUID reply fails cleanly — nothing
//    is fabricated.
//  * Upload + bind step: AssetUploadRequest (Xfer above 1000
//    bytes), then UpdateInventoryItem carrying a unique
//    callbackId and the upload transactionId; confirmation is
//    awaited (min of the 1500 ms update timeout and the session
//    confirm timeout) with the same bounded folder-refresh
//    fallback; a confirmed assetId different from the uploaded
//    one is a rejection, not a success.
//  * Delivery matching is shared by UpdateCreateInventoryItem
//    and BulkUpdateInventory: creations match by callbackId or
//    transactionId, updates by callbackId, transactionId, or
//    (itemId, expectedAssetId). callbackId 0 and NULL_UUID
//    transactionIds never match. Pending updates are capped at
//    64 and cleared on logout.
//  * Copy saves reset permissions to owner full-perm defaults
//    (base/owner PERM_ALL, group/everyone 0, next-owner masked
//    to 32 bits, creator = owner = agent, lastOwner/group null)
//    and reset sale info to not-for-sale defaults. In-place
//    saves keep the item's existing masks.
//  * Fetch prefers the live worn assetId, reads through the
//    disk cache (wearable_bodypart_<id> / wearable_clothing_<id>,
//    plus the legacy wearable_<id> shape key), and aborts
//    retryably when an existing non-null asset cannot be fetched
//    or parsed — never a fabricated blank wearable.
//  * COF link sync is checked before wearing/baking: a failed
//    syncAddItems aborts without mutating worn state and
//    without triggering appearance update/bake.
//
// Origin defects NOT copied (validated here instead):
//  1. Folder-refresh fallback accepted the first new item of the
//     right assetType even when its name did not match, so an
//     unrelated concurrent creation could be bound as the saved
//     wearable. Here a fallback candidate must match the saved
//     name (case-insensitive); ambiguity fails retryably.
//  2. A transactionId alone resolved a pending update against
//     any item in the delivery. Here a transaction match must
//     also carry the expected itemId (callbackId match and the
//     (itemId, assetId) pair are unchanged).
//  3. The pending-update registry silently evicted the oldest
//     entry past 64, leaving its waiter to time out. Here
//     registration returns the evicted entries so the shell can
//     fail them immediately and retryably.
//  4. Timeouts / poll counts were mutable and unbounded (zero
//     or negative values would skip acknowledgement entirely).
//     Here they clamp to sane bounds.
//  5. Blank wearable names were passed through after trimming
//     in some paths. Here a blank name is rejected before any
//     message is planned; names/descriptions are capped.
//
// UNVERIFIED-ON-APPLE (G-566-mac-1 live wiring, G-566-mac-2
// Xcode/Appetize). Policy + vectors only; no live call sites
// yet. Catch-ups noted, not folded in: #573 test infrastructure
// and #487 gyro still owed on macOS.

import Foundation

// MARK: - Pipeline shape

public enum MacWearableSaveKind566: String, CaseIterable, Equatable {
    case inPlace
    case copy
    case shapeSync
    case wornShape
    case wornShapeAs
    case uploadOnly

    /// Copy-style saves create a new inventory item and reset
    /// permissions/sale info; in-place and upload-only bind a
    /// new asset to the existing item.
    public var createsItem: Bool {
        switch self {
        case .copy, .wornShapeAs: return true
        case .inPlace, .shapeSync, .wornShape, .uploadOnly: return false
        }
    }

    public var resetsPermissionsAndSaleInfo: Bool { createsItem }
}

public enum MacWearableStep566: String, CaseIterable, Equatable {
    case resolveFolder
    case createInventoryItem
    case awaitCreation
    case assetUploadRequest
    case updateInventoryItem
    case awaitConfirmation
    case cacheAssetBytes
    case syncCofLinks
    case wearAndBake
}

public enum MacWearableUdp566 {
    public static let bodyPartAssetType = 13
    public static let clothingAssetType = 5
    public static let wearableInvType = 18
    public static let clothingFolderTypeDefault = 5
    public static let xferThresholdBytes = 1000
    public static let maxPendingUpdates = 64
    public static let maxNameLength = 63
    public static let maxDescriptionLength = 127

    /// Ordered plan for one save. COF sync and wear/bake only
    /// follow a confirmed bind; upload-only stops at the cache.
    public static func plan(kind: MacWearableSaveKind566,
                            wearAfterSave: Bool) -> [MacWearableStep566] {
        var steps: [MacWearableStep566] = []
        if kind.createsItem {
            steps += [.resolveFolder, .createInventoryItem, .awaitCreation]
        }
        steps += [.assetUploadRequest, .updateInventoryItem,
                  .awaitConfirmation, .cacheAssetBytes]
        if wearAfterSave && kind != .uploadOnly {
            steps += [.syncCofLinks, .wearAndBake]
        }
        return steps
    }

    /// Wearables never route to NewFileAgentInventory; that cap
    /// remains for non-wearable assets only.
    public static func usesNewFileAgentInventory(isWearable: Bool) -> Bool {
        !isWearable
    }

    public static func assetType(isBodyPart: Bool) -> Int {
        isBodyPart ? bodyPartAssetType : clothingAssetType
    }

    public static func needsXfer(payloadBytes: Int) -> Bool {
        payloadBytes > xferThresholdBytes
    }

    // MARK: - Names

    /// Trimmed, capped name; nil when blank (defect 5).
    public static func cleanName(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return String(trimmed.prefix(maxNameLength))
    }

    public static func cleanDescription(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return String(trimmed.prefix(maxDescriptionLength))
    }

    // MARK: - Folder resolution

    /// Explicit folder wins unless null; then the Body Parts /
    /// Clothing default folder; then the inventory root; else
    /// nil, which the shell turns into the retryable
    /// "folder is not available yet" failure.
    public static func resolveTargetFolder(explicit: UUID?,
                                           isBodyPart: Bool,
                                           bodyPartsFolder: UUID?,
                                           clothingFolder: UUID?,
                                           rootFolder: UUID?) -> UUID? {
        if let explicit, explicit != MacWearableUdp566.nullUUID {
            return explicit
        }
        let fallback = isBodyPart ? bodyPartsFolder : clothingFolder
        if let fallback, fallback != MacWearableUdp566.nullUUID {
            return fallback
        }
        if let rootFolder, rootFolder != MacWearableUdp566.nullUUID {
            return rootFolder
        }
        return nil
    }

    public static let nullUUID =
        UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    // MARK: - Timing (defect 4: clamped)

    public struct Timing566: Equatable {
        public var createTimeoutMs: Int
        public var updateTimeoutMs: Int
        public var fallbackPollAttempts: Int
        public var fallbackPollDelayMs: Int

        public init(createTimeoutMs: Int = 1500,
                    updateTimeoutMs: Int = 1500,
                    fallbackPollAttempts: Int = 4,
                    fallbackPollDelayMs: Int = 450) {
            self.createTimeoutMs = min(10000, max(100, createTimeoutMs))
            self.updateTimeoutMs = min(10000, max(100, updateTimeoutMs))
            self.fallbackPollAttempts = min(8, max(0, fallbackPollAttempts))
            self.fallbackPollDelayMs = min(5000, max(10, fallbackPollDelayMs))
        }

        /// Confirmation wait is the min of the update timeout
        /// and the session-wide confirm timeout (also clamped).
        public func confirmTimeoutMs(sessionConfirmTimeoutMs: Int) -> Int {
            min(updateTimeoutMs, min(10000, max(100, sessionConfirmTimeoutMs)))
        }

        /// First poll waits the base delay; later polls wait
        /// delay * 4/3 (450 -> 600), at least 1 ms.
        public func pollDelayMs(attempt: Int) -> Int {
            if attempt <= 0 { return fallbackPollDelayMs }
            return max(1, fallbackPollDelayMs * 4 / 3)
        }
    }

    // MARK: - Permissions / sale info for copies

    public struct CopyPermissions566: Equatable {
        public var baseMask: UInt32
        public var ownerMask: UInt32
        public var groupMask: UInt32
        public var everyoneMask: UInt32
        public var nextOwnerMask: UInt32
        public var creatorId: UUID
        public var ownerId: UUID
        public var lastOwnerId: UUID
        public var groupId: UUID
    }

    /// PERM_ALL as already used by MacInventory's defaults;
    /// default next-owner mask MOVE|MODIFY|COPY (581632) as in
    /// MacAssetUpload. Next-owner is masked to 32 bits.
    public static let permAll: UInt32 = 0x7FFFFFFF
    public static let defaultNextOwnerMask: UInt32 = 581632

    public static func copyPermissions(agentId: UUID,
                                       nextOwnerMask: UInt64) -> CopyPermissions566 {
        CopyPermissions566(
            baseMask: permAll,
            ownerMask: permAll,
            groupMask: 0,
            everyoneMask: 0,
            nextOwnerMask: UInt32(nextOwnerMask & 0xFFFFFFFF),
            creatorId: agentId,
            ownerId: agentId,
            lastOwnerId: nullUUID,
            groupId: nullUUID)
    }

    /// Sale info reset for copies: not for sale, price 0.
    public struct SaleInfo566: Equatable {
        public var forSale: Bool
        public var salePrice: Int
        public init(forSale: Bool = false, salePrice: Int = 0) {
            self.forSale = forSale
            self.salePrice = max(0, salePrice)
        }
    }

    // MARK: - Delivery matching

    public struct PendingCreation566: Equatable {
        public var callbackId: Int64
        public var transactionId: UUID
        public var folderId: UUID
        public init(callbackId: Int64, transactionId: UUID, folderId: UUID) {
            self.callbackId = callbackId
            self.transactionId = transactionId
            self.folderId = folderId
        }
    }

    public struct PendingUpdate566: Equatable {
        public var callbackId: Int64
        public var transactionId: UUID
        public var itemId: UUID
        public var expectedAssetId: UUID
        public init(callbackId: Int64, transactionId: UUID,
                    itemId: UUID, expectedAssetId: UUID) {
            self.callbackId = callbackId
            self.transactionId = transactionId
            self.itemId = itemId
            self.expectedAssetId = expectedAssetId
        }
    }

    public struct DeliveredItem566: Equatable {
        public var itemId: UUID
        public var assetId: UUID?
        public var parentId: UUID
        public var callbackId: Int64
        public var transactionId: UUID
        public init(itemId: UUID, assetId: UUID?, parentId: UUID,
                    callbackId: Int64, transactionId: UUID) {
            self.itemId = itemId
            self.assetId = assetId
            self.parentId = parentId
            self.callbackId = callbackId
            self.transactionId = transactionId
        }
    }

    /// Creation match: nonzero callbackId, or a non-null
    /// transactionId landing in the expected folder.
    public static func creationMatches(pending: PendingCreation566,
                                       delivered: DeliveredItem566) -> Bool {
        if delivered.itemId == nullUUID { return false }
        if delivered.callbackId != 0 && pending.callbackId == delivered.callbackId {
            return true
        }
        return delivered.transactionId != nullUUID
            && pending.transactionId == delivered.transactionId
            && delivered.parentId == pending.folderId
    }

    /// Update match: nonzero callbackId, or transactionId plus
    /// the expected item (defect 2), or the (itemId, assetId)
    /// pair. A null delivered asset never pair-matches.
    public static func updateMatches(pending: PendingUpdate566,
                                     delivered: DeliveredItem566) -> Bool {
        if delivered.itemId == nullUUID { return false }
        if delivered.callbackId != 0 && pending.callbackId == delivered.callbackId {
            return true
        }
        if delivered.transactionId != nullUUID
            && pending.transactionId == delivered.transactionId
            && delivered.itemId == pending.itemId {
            return true
        }
        return delivered.itemId == pending.itemId
            && delivered.assetId != nil
            && delivered.assetId == pending.expectedAssetId
    }

    /// Bounded pending-update registry (defect 3): registering
    /// past the cap returns the evicted oldest entries so the
    /// shell fails them immediately instead of hanging.
    public struct PendingRegistry566: Equatable {
        public private(set) var entries: [PendingUpdate566] = []
        public init() {}

        public mutating func register(_ entry: PendingUpdate566) -> [PendingUpdate566] {
            entries.append(entry)
            var evicted: [PendingUpdate566] = []
            while entries.count > MacWearableUdp566.maxPendingUpdates {
                evicted.append(entries.removeFirst())
            }
            return evicted
        }

        public mutating func remove(callbackId: Int64) {
            entries.removeAll { $0.callbackId == callbackId }
        }

        /// Logout teardown clears every pending update.
        public mutating func clearOnLogout() -> [PendingUpdate566] {
            let drained = entries
            entries = []
            return drained
        }
    }

    // MARK: - Folder-refresh fallback (defect 1)

    public struct FolderItem566: Equatable {
        public var itemId: UUID
        public var name: String
        public var assetType: Int
        public init(itemId: UUID, name: String, assetType: Int) {
            self.itemId = itemId
            self.name = name
            self.assetType = assetType
        }
    }

    public enum FallbackVerdict566: Equatable {
        case found(UUID)
        case notYet
        case ambiguous
    }

    /// A fallback candidate must be new (not in beforeIds),
    /// non-null, of the expected assetType, AND name-matching.
    /// Two or more matches are ambiguous, never first-wins.
    public static func fallbackCandidate(items: [FolderItem566],
                                         beforeIds: Set<UUID>,
                                         expectedAssetType: Int,
                                         expectedName: String) -> FallbackVerdict566 {
        let matches = items.filter {
            $0.itemId != nullUUID
                && !beforeIds.contains($0.itemId)
                && $0.assetType == expectedAssetType
                && $0.name.lowercased() == expectedName.lowercased()
        }
        if matches.isEmpty { return .notYet }
        if matches.count > 1 { return .ambiguous }
        return .found(matches[0].itemId)
    }

    /// Update fallback: the refreshed item confirms only when
    /// its assetId is exactly the uploaded one.
    public static func updateFallbackConfirms(fetchedItemId: UUID?,
                                              fetchedAssetId: UUID?,
                                              expectedItemId: UUID,
                                              uploadedAssetId: UUID) -> Bool {
        fetchedItemId == expectedItemId && fetchedAssetId == uploadedAssetId
    }

    // MARK: - Confirmation verdict

    public enum ConfirmVerdict566: Equatable {
        case confirmed(assetId: UUID)
        case rejected
        case timedOutRetryable
    }

    /// Null item = timeout (retryable, nothing fabricated). A
    /// confirmed asset different from the uploaded one is a
    /// rejection. A null confirmed asset falls back to the
    /// uploaded assetId, as in the origin.
    public static func confirmVerdict(confirmedItemId: UUID?,
                                      confirmedAssetId: UUID?,
                                      uploadedAssetId: UUID) -> ConfirmVerdict566 {
        guard let confirmedItemId, confirmedItemId != nullUUID else {
            return .timedOutRetryable
        }
        let asset = (confirmedAssetId != nil && confirmedAssetId != nullUUID)
            ? confirmedAssetId! : uploadedAssetId
        if asset != uploadedAssetId { return .rejected }
        return .confirmed(assetId: asset)
    }

    // MARK: - Fetch / cache

    public static func cacheKey(isBodyPart: Bool, assetId: UUID) -> String {
        "wearable_" + (isBodyPart ? "bodypart" : "clothing")
            + "_" + assetId.uuidString.lowercased()
    }

    /// Legacy shape key, read as a fallback for shapes only.
    public static func legacyShapeCacheKey(assetId: UUID) -> String {
        "wearable_" + assetId.uuidString.lowercased()
    }

    public enum FetchVerdict566: Equatable {
        case useCached
        case fetchFromGrid
        case abortRetryable
        case noExistingAsset
    }

    /// Existing non-null asset: cache hit uses it; a miss goes
    /// to the grid; fetch/parse failure aborts retryably rather
    /// than fabricating a blank wearable. No existing asset is
    /// the only path that starts from defaults.
    public static func fetchVerdict(existingAssetId: UUID?,
                                    cacheHit: Bool,
                                    gridFetchSucceeded: Bool?,
                                    parsed: Bool?) -> FetchVerdict566 {
        guard let existingAssetId, existingAssetId != nullUUID else {
            return .noExistingAsset
        }
        if cacheHit {
            return parsed == false ? .abortRetryable : .useCached
        }
        guard let gridFetchSucceeded else { return .fetchFromGrid }
        if !gridFetchSucceeded { return .abortRetryable }
        return parsed == true ? .useCached : .abortRetryable
    }

    // MARK: - COF gate

    /// Wear/bake may proceed only after a checked COF sync.
    /// On failure: no worn-state mutation, no appearance
    /// update, no bake — the save reports retryable failure.
    public static func mayWearAndBake(cofSyncSucceeded: Bool) -> Bool {
        cofSyncSucceeded
    }

    // MARK: - macOS shell parameters

    /// Menu-bar commands for the save flows (Command-S /
    /// Shift-Command-S); disabled while a save is in flight so
    /// a second pipeline cannot interleave on the same item.
    public struct MenuCommand566: Equatable {
        public var title: String
        public var keyEquivalent: String
        public var shift: Bool
        public var enabled: Bool
    }

    public static func menuCommands(saveInFlight: Bool) -> [MenuCommand566] {
        [MenuCommand566(title: "Save Wearable", keyEquivalent: "s",
                        shift: false, enabled: !saveInFlight),
         MenuCommand566(title: "Save Wearable As…", keyEquivalent: "s",
                        shift: true, enabled: !saveInFlight)]
    }

    /// Name-sheet keys: Return confirms, Escape cancels and
    /// sends nothing.
    public static func sheetKeyAction(key: String) -> String {
        switch key {
        case "return", "enter": return "confirm"
        case "escape": return "cancel"
        default: return "ignore"
        }
    }
}

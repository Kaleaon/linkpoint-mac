import Foundation

// Mirror cycle 473 (macOS) — Android PR #190 merge 1878bf86
// inventory tabs/filters, outbound sharing guards, item
// properties, background crawler, as ONE bounded contract /
// policy chunk. Credited existing mac code (not duplicated):
// MacInventoryItem masks/sale fields (cycle 461),
// MacInventoryState children/search/trash/protected helpers,
// resolveItem/findItem/effectiveAssetType (cycle 420),
// MacInventoryFilterTab asset-family tabs + favourites
// (cycle 140 — a different axis: asset family, kept),
// MacInventoryActionCapabilities organization actions.
// This file adds only the PR #190 gap: All/Recent/Worn/Inbox
// tab model + asset/permission filter chips, permission
// bitmask helpers + effectiveAllowedMask clamp, sharing
// guards, properties-update intent, crawler bounds.
//
// macOS translation (DIFFERENT PARAMETERS RULE): tabs are a
// segmented control / sidebar scope in a resizable multi-
// window inventory workspace (keyboard navigable, Cmd-1..4
// scope shortcuts are host wiring), sharing/properties are
// context-menu + menu-bar intents opening desktop sheets —
// never Android's bottom sheet / phone tab row. No wire
// behaviour is invented here: intents stop at the shell
// boundary; AISv3 PATCH / UpdateInventoryItem (low 266) /
// INVENTORY_OFFERED sending is base/session-owed.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

// MARK: - Permission bitmask (Android InventoryPermissions)

public enum MacInventoryPermissions473 {
    public static let transfer: UInt32 = 0x0000_2000
    public static let modify: UInt32 = 0x0000_4000
    public static let copy: UInt32 = 0x0000_8000
    public static let move: UInt32 = 0x0008_0000
    public static let all: UInt32 = 0x7FFF_FFFF
    public static let cmt: UInt32 = copy | modify | transfer

    public static func canOwnerCopy(_ item: MacInventoryItem) -> Bool {
        item.ownerMask & copy != 0
    }
    public static func canOwnerModify(_ item: MacInventoryItem) -> Bool {
        item.ownerMask & modify != 0
    }
    public static func canOwnerTransfer(_ item: MacInventoryItem) -> Bool {
        item.ownerMask & transfer != 0
    }
    public static func canBaseCopy(_ item: MacInventoryItem) -> Bool {
        item.baseMask & copy != 0
    }
    public static func canBaseModify(_ item: MacInventoryItem) -> Bool {
        item.baseMask & modify != 0
    }
    public static func canBaseTransfer(_ item: MacInventoryItem) -> Bool {
        item.baseMask & transfer != 0
    }
    public static func canNextOwnerCopy(_ item: MacInventoryItem) -> Bool {
        item.nextOwnerMask & copy != 0
    }
    public static func canNextOwnerModify(_ item: MacInventoryItem) -> Bool {
        item.nextOwnerMask & modify != 0
    }
    public static func canNextOwnerTransfer(_ item: MacInventoryItem) -> Bool {
        item.nextOwnerMask & transfer != 0
    }
    public static func canGroupCopy(_ item: MacInventoryItem) -> Bool {
        item.groupMask & copy != 0
    }
    public static func canEveryoneCopy(_ item: MacInventoryItem) -> Bool {
        item.everyoneMask & copy != 0
    }

    /// Intersection of ownerMask and baseMask: bits the
    /// current owner is permitted to grant. Clamping against
    /// this can only narrow, never widen.
    public static func effectiveAllowedMask(_ item: MacInventoryItem) -> UInt32 {
        item.ownerMask & item.baseMask
    }

    /// Android `permissionSummary()` verbatim.
    public static func permissionSummary(_ item: MacInventoryItem) -> String {
        let c = canOwnerCopy(item) ? "Copy" : "No Copy"
        let m = canOwnerModify(item) ? "Mod" : "No Mod"
        let t = canOwnerTransfer(item) ? "Trans" : "No Trans"
        return "\(c) · \(m) · \(t)"
    }

    /// Android `saleTypeLabel` verbatim (LLSaleInfo EForSale:
    /// 0 not for sale, 1 original, 2 copy, 3 contents).
    public static func saleTypeLabel(_ saleType: Int) -> String {
        switch saleType {
        case 1: return "Original"
        case 2: return "Copy"
        case 3: return "Contents"
        default: return "Not for sale"
        }
    }
}

// MARK: - Tabs + filters (Android InventoryTab / filter chips)

/// PR #190 scope tabs. Distinct from cycle-140
/// MacInventoryFilterTab (asset-family + favourites): the
/// desktop window composes scope (this) with family chips.
public enum MacInventoryScopeTab473: String, CaseIterable, Equatable {
    case all = "All"
    case recent = "Recent"
    case worn = "Worn"
    case inbox = "Inbox"

    public var label: String { rawValue }
    /// Host menu-bar shortcut index (Cmd-1 ... Cmd-4).
    public var shortcutIndex: Int {
        switch self {
        case .all: return 1
        case .recent: return 2
        case .worn: return 3
        case .inbox: return 4
        }
    }
}

public enum MacInventoryAssetFilter473: String, CaseIterable, Equatable {
    case all = "All"
    case clothing = "Clothing"
    case objects = "Objects"
    case landmarks = "Landmarks"
    case notecards = "Notecards"
    case textures = "Textures"
    case animations = "Animations"

    public var label: String { rawValue }
    /// Android assetTypes sets verbatim (empty for All).
    public var assetTypes: Set<Int> {
        switch self {
        case .all: return []
        case .clothing:
            return [MacInventoryAssetType.clothing, MacInventoryAssetType.bodyPart]
        case .objects:
            return [MacInventoryAssetType.object, MacInventoryAssetType.mesh]
        case .landmarks: return [MacInventoryAssetType.landmark]
        case .notecards: return [MacInventoryAssetType.notecard]
        case .textures: return [MacInventoryAssetType.texture]
        case .animations:
            return [MacInventoryAssetType.animation, MacInventoryAssetType.gesture]
        }
    }
}

public enum MacInventoryPermissionFilter473: String, CaseIterable, Equatable, Hashable {
    case transferable = "Transfer"
    case copyable = "Copy"
    case modifiable = "Modify"

    public var label: String { rawValue }
}

public struct MacInventoryFilterState473: Equatable {
    public var tab: MacInventoryScopeTab473
    public var assetFilter: MacInventoryAssetFilter473
    public var permissionFilters: Set<MacInventoryPermissionFilter473>
    public var includeTrash: Bool

    public init(tab: MacInventoryScopeTab473 = .all,
                assetFilter: MacInventoryAssetFilter473 = .all,
                permissionFilters: Set<MacInventoryPermissionFilter473> = [],
                includeTrash: Bool = false) {
        self.tab = tab
        self.assetFilter = assetFilter
        self.permissionFilters = permissionFilters
        self.includeTrash = includeTrash
    }

    public var hasActiveItemFilter: Bool {
        assetFilter != .all || !permissionFilters.isEmpty
    }
}

public enum MacInventoryTabsPolicy473 {
    /// FT_INBOX (Received Items) / FT_CURRENT_OUTFIT.
    public static let ftInbox = 50
    public static let ftCurrentOutfit = 46

    public static func receivedItemsFolderId(state: MacInventoryState) -> String? {
        state.folders.values.first { $0.typeDefault == ftInbox }?.id
    }
    public static func currentOutfitFolderId(state: MacInventoryState) -> String? {
        state.folders.values.first { $0.typeDefault == ftCurrentOutfit }?.id
    }

    /// Deduplicated loaded items (Android `allLoadedItems`).
    public static func allLoadedItems(state: MacInventoryState,
                                      excludeTrash: Bool = false) -> [MacInventoryItem] {
        var seen = Set<String>()
        var out: [MacInventoryItem] = []
        for list in state.items.values {
            for item in list {
                if excludeTrash && state.isItemInTrash(item) { continue }
                if seen.insert(item.id).inserted { out.append(item) }
            }
        }
        return out
    }

    public static func totalLoadedItemCount(state: MacInventoryState) -> Int {
        var seen = Set<String>()
        for list in state.items.values {
            for item in list { seen.insert(item.id) }
        }
        return seen.count
    }

    /// Inbox badge count for the tab/sidebar (loaded items).
    public static func inboxBadgeCount(state: MacInventoryState) -> Int {
        guard let inbox = receivedItemsFolderId(state: state) else { return 0 }
        return (state.items[inbox] ?? []).count
    }

    /// Android `matchesFilters`: query hits item or resolved
    /// link target name/description; asset chip matches the
    /// effective (link-resolved) type; every permission chip
    /// must hold on the resolved item.
    public static func matchesFilters(state: MacInventoryState,
                                      item: MacInventoryItem,
                                      query: String,
                                      filter: MacInventoryFilterState473) -> Bool {
        let resolved = state.resolveItem(item)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if !trimmed.isEmpty {
            let hit = [item.name, resolved.name, item.description, resolved.description]
                .contains { $0.range(of: trimmed, options: .caseInsensitive) != nil }
            if !hit { return false }
        }
        let eff = state.effectiveAssetType(item)
        let typeMatches: Bool
        switch filter.assetFilter {
        case .all: typeMatches = true
        case .clothing:
            typeMatches = eff == MacInventoryAssetType.clothing
                || eff == MacInventoryAssetType.bodyPart
        case .objects:
            typeMatches = eff == MacInventoryAssetType.object
                || eff == MacInventoryAssetType.mesh
        case .landmarks: typeMatches = eff == MacInventoryAssetType.landmark
        case .notecards: typeMatches = eff == MacInventoryAssetType.notecard
        case .textures: typeMatches = eff == MacInventoryAssetType.texture
        case .animations:
            typeMatches = eff == MacInventoryAssetType.animation
                || eff == MacInventoryAssetType.gesture
        }
        if !typeMatches { return false }
        for perm in filter.permissionFilters {
            let ok: Bool
            switch perm {
            case .transferable:
                ok = MacInventoryPermissions473.canOwnerTransfer(resolved)
            case .copyable:
                ok = MacInventoryPermissions473.canOwnerCopy(resolved)
            case .modifiable:
                ok = MacInventoryPermissions473.canOwnerModify(resolved)
            }
            if !ok { return false }
        }
        return true
    }

    private static func byRecent(_ a: MacInventoryItem, _ b: MacInventoryItem) -> Bool {
        if a.creationDate != b.creationDate { return a.creationDate > b.creationDate }
        return a.name.lowercased() < b.name.lowercased()
    }
    private static func byName(_ a: MacInventoryItem, _ b: MacInventoryItem) -> Bool {
        a.name.lowercased() < b.name.lowercased()
    }

    /// Android `resolveVisibleEntries` (tab form), verbatim
    /// ordering: All = folder children, or global matched
    /// sorted by name when searching/filtering; Recent =
    /// non-link loaded items newest-first; Worn = worn list
    /// resolved, then Current Outfit items, deduped, name
    /// sorted; Inbox = Received Items children + items
    /// newest-first (empty, non-global, when no inbox).
    public static func resolveVisibleEntries(
        state: MacInventoryState,
        currentFolderId: String,
        query: String,
        filter: MacInventoryFilterState473,
        worn: [MacWornWearable] = []
    ) -> MacInventoryVisibleEntries {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        switch filter.tab {
        case .all:
            if trimmed.isEmpty && !filter.hasActiveItemFilter {
                return MacInventoryVisibleEntries(
                    isGlobalSearch: false,
                    folders: state.children(currentFolderId),
                    items: state.items[currentFolderId] ?? [])
            }
            var folders: [MacInventoryFolder] = []
            if !trimmed.isEmpty && !filter.hasActiveItemFilter {
                folders = state.searchFolders(trimmed).filter { folder in
                    filter.includeTrash
                        || !(state.trashFolderId().map {
                            state.isInSubtree(folder.id, $0)
                        } ?? false)
                }
            }
            let source = allLoadedItems(state: state,
                                        excludeTrash: !filter.includeTrash)
            let items = source
                .filter { matchesFilters(state: state, item: $0,
                                         query: trimmed, filter: filter) }
                .sorted(by: byName)
            return MacInventoryVisibleEntries(isGlobalSearch: true,
                                              folders: folders, items: items)
        case .recent:
            let items = allLoadedItems(state: state,
                                       excludeTrash: !filter.includeTrash)
                .filter { !$0.isLink
                    && matchesFilters(state: state, item: $0,
                                      query: trimmed, filter: filter) }
                .sorted(by: byRecent)
            return MacInventoryVisibleEntries(isGlobalSearch: true,
                                              folders: [], items: items)
        case .worn:
            var seen = Set<String>()
            var list: [MacInventoryItem] = []
            for entry in worn {
                if let found = state.findItem(entry.itemId) {
                    let resolved = state.resolveItem(found)
                    if seen.insert(resolved.id).inserted { list.append(resolved) }
                }
            }
            if let cof = currentOutfitFolderId(state: state) {
                for raw in state.items[cof] ?? [] {
                    let resolved = state.resolveItem(raw)
                    if seen.insert(resolved.id).inserted { list.append(resolved) }
                }
            }
            let items = list
                .filter { matchesFilters(state: state, item: $0,
                                         query: trimmed, filter: filter) }
                .sorted(by: byName)
            return MacInventoryVisibleEntries(isGlobalSearch: true,
                                              folders: [], items: items)
        case .inbox:
            guard let inbox = receivedItemsFolderId(state: state) else {
                return MacInventoryVisibleEntries(isGlobalSearch: false,
                                                  folders: [], items: [])
            }
            let folders: [MacInventoryFolder] = filter.hasActiveItemFilter
                ? []
                : state.children(inbox).filter {
                    trimmed.isEmpty
                        || $0.name.range(of: trimmed,
                                         options: .caseInsensitive) != nil
                }
            let items = (state.items[inbox] ?? [])
                .filter { matchesFilters(state: state, item: $0,
                                         query: trimmed, filter: filter) }
                .sorted(by: byRecent)
            return MacInventoryVisibleEntries(isGlobalSearch: false,
                                              folders: folders, items: items)
        }
    }
}

// MARK: - Sharing guards (Android capabilities + share verbs)

public struct MacInventoryShareCapabilities473: Equatable {
    public let canShare: Bool
    public let requiresNoCopyTransferConfirm: Bool
    public let canViewProperties: Bool
}

public enum MacInventoryShareDecision473: Equatable {
    /// Offer intent may proceed to the session layer.
    /// bucketAssetType: item asset type, or 8 (AT_CATEGORY)
    /// for a folder — Android encodeInventoryOfferBucket.
    case allowed(bucketAssetType: Int, requiresNoCopyConfirm: Bool)
    case blocked(reason: String)
}

public enum MacInventorySharingPolicy473 {
    public static let atCategory = 8

    /// Android `capabilitiesFor` share fields: folders share
    /// only when not protected / not in Trash / not Trash
    /// root; items only when transferable, non-link, not in
    /// Trash; no-copy transferable needs confirmation;
    /// properties viewable for items, not folders.
    public static func capabilities(state: MacInventoryState,
                                    target: MacInventoryTarget)
        -> MacInventoryShareCapabilities473 {
        switch target {
        case .folder(let folder):
            let protected = state.isProtectedFolder(folder.id)
            let trashId = state.trashFolderId()
            let isTrashRoot = folder.typeDefault == macTrashTypeDefault
                || (trashId != nil && folder.id == trashId)
            let inTrash = state.isFolderInTrash(folder.id)
            return MacInventoryShareCapabilities473(
                canShare: !protected && !inTrash && !isTrashRoot,
                requiresNoCopyTransferConfirm: false,
                canViewProperties: false)
        case .item(let item):
            let transferable = !state.isItemInTrash(item) && !item.isLink
                && MacInventoryPermissions473.canOwnerTransfer(item)
            return MacInventoryShareCapabilities473(
                canShare: transferable,
                requiresNoCopyTransferConfirm: transferable
                    && !MacInventoryPermissions473.canOwnerCopy(item),
                canViewProperties: true)
        }
    }

    /// Android `shareInventoryItem` guard order: recipient
    /// non-null, item exists (caller), not a link, owner
    /// transfer bit set. Trash also blocks (capabilities).
    public static func shareItemDecision(state: MacInventoryState,
                                         item: MacInventoryItem,
                                         recipientId: String)
        -> MacInventoryShareDecision473 {
        if recipientId.isEmpty || recipientId == MacInventoryItem.nullUuid {
            return .blocked(reason: "Recipient UUID cannot be null.")
        }
        if item.isLink {
            return .blocked(reason: "Inventory links cannot be shared directly.")
        }
        if !MacInventoryPermissions473.canOwnerTransfer(item) {
            return .blocked(reason: "This item is not transferable.")
        }
        if state.isItemInTrash(item) {
            return .blocked(reason: "Items in Trash cannot be shared.")
        }
        return .allowed(
            bucketAssetType: item.assetType,
            requiresNoCopyConfirm: !MacInventoryPermissions473.canOwnerCopy(item))
    }

    /// Android `shareInventoryFolder`: protected system
    /// folders (typeDefault != -1 or root) and Trash are
    /// blocked; user folders offer as AT_CATEGORY (8).
    public static func shareFolderDecision(state: MacInventoryState,
                                           folder: MacInventoryFolder,
                                           recipientId: String)
        -> MacInventoryShareDecision473 {
        if recipientId.isEmpty || recipientId == MacInventoryItem.nullUuid {
            return .blocked(reason: "Recipient UUID cannot be null.")
        }
        if state.isProtectedFolder(folder.id) {
            return .blocked(reason: "Protected system folders cannot be shared.")
        }
        let trashId = state.trashFolderId()
        if folder.typeDefault == macTrashTypeDefault
            || (trashId != nil && folder.id == trashId)
            || state.isFolderInTrash(folder.id) {
            return .blocked(reason: "Trash cannot be shared.")
        }
        return .allowed(bucketAssetType: atCategory,
                        requiresNoCopyConfirm: false)
    }
}

// MARK: - Properties-update intent (Android clamped update)

/// Requested edits; nil = leave unchanged (Android
/// InventoryItemPropertiesUpdate).
public struct MacInventoryPropertiesUpdate473: Equatable {
    public var name: String?
    public var description: String?
    public var nextOwnerMask: UInt32?
    public var groupMask: UInt32?
    public var everyoneMask: UInt32?
    public var saleType: Int?
    public var salePrice: Int?
    public var groupId: String?
    public var groupOwned: Bool?

    public init(name: String? = nil, description: String? = nil,
                nextOwnerMask: UInt32? = nil, groupMask: UInt32? = nil,
                everyoneMask: UInt32? = nil, saleType: Int? = nil,
                salePrice: Int? = nil, groupId: String? = nil,
                groupOwned: Bool? = nil) {
        self.name = name
        self.description = description
        self.nextOwnerMask = nextOwnerMask
        self.groupMask = groupMask
        self.everyoneMask = everyoneMask
        self.saleType = saleType
        self.salePrice = salePrice
        self.groupId = groupId
        self.groupOwned = groupOwned
    }
}

public enum MacInventoryPropertiesDecision473: Equatable {
    /// Sanitized update + candidate field values for the
    /// session layer (AISv3 PATCH, UDP fallback — base-owed).
    case allowed(update: MacInventoryPropertiesUpdate473)
    case invalid(reason: String)
}

public enum MacInventoryPropertiesPolicy473 {
    /// One mask clamp, Android verbatim: requested CMT bits
    /// intersected with effectiveAllowedMask (owner & base —
    /// never widen), non-CMT bits preserved from current.
    public static func clampMask(requested: UInt32, current: UInt32,
                                 allowed: UInt32) -> UInt32 {
        (requested & allowed) | (current & ~MacInventoryPermissions473.cmt)
    }

    /// Android `updateInventoryItemPropertiesAsync`
    /// sanitization: name trimmed, max 63, blank = unchanged;
    /// description max 127; next-owner/group/everyone masks
    /// clamped; sale type 0...3; sale price >= 0.
    public static func sanitize(item: MacInventoryItem,
                                update: MacInventoryPropertiesUpdate473)
        -> MacInventoryPropertiesDecision473 {
        if let saleType = update.saleType, !(0...3).contains(saleType) {
            return .invalid(reason: "Invalid sale type: \(saleType)")
        }
        if let salePrice = update.salePrice, salePrice < 0 {
            return .invalid(reason: "Sale price cannot be negative")
        }
        let allowed = MacInventoryPermissions473.effectiveAllowedMask(item)
        var clean = update
        if let name = update.name {
            let trimmed = String(name.trimmingCharacters(in: .whitespaces)
                .prefix(63))
            clean.name = trimmed.isEmpty ? nil : trimmed
        }
        if let description = update.description {
            clean.description = String(description.prefix(127))
        }
        if let mask = update.nextOwnerMask {
            clean.nextOwnerMask = clampMask(requested: mask,
                                            current: item.nextOwnerMask,
                                            allowed: allowed)
        }
        if let mask = update.groupMask {
            clean.groupMask = clampMask(requested: mask,
                                        current: item.groupMask,
                                        allowed: allowed)
        }
        if let mask = update.everyoneMask {
            clean.everyoneMask = clampMask(requested: mask,
                                           current: item.everyoneMask,
                                           allowed: allowed)
        }
        return .allowed(update: clean)
    }

    /// Switch enablement for the properties sheet: a CMT bit
    /// may be offered only when effectiveAllowedMask holds
    /// it (Android owner-mask-constrained switches).
    public static func canOffer(item: MacInventoryItem, bit: UInt32) -> Bool {
        MacInventoryPermissions473.effectiveAllowedMask(item) & bit != 0
    }
}

// MARK: - Background crawler bounds (Android start/stop crawl)

public struct MacInventoryCrawlProgress473: Equatable {
    public var isCrawling: Bool
    public var loadedFolders: Int
    public var totalFolders: Int
    public var indexedItems: Int

    public init(isCrawling: Bool = false, loadedFolders: Int = 0,
                totalFolders: Int = 0, indexedItems: Int = 0) {
        self.isCrawling = isCrawling
        self.loadedFolders = loadedFolders
        self.totalFolders = totalFolders
        self.indexedItems = indexedItems
    }
}

public enum MacInventoryCrawlStopReason473: Equatable {
    case teardown
    case leftInventoryWindow
    case disconnected
    case completed
    case manual
}

public enum MacInventoryCrawlerPolicy473 {
    /// Android defaults/caps: batches of 8 folders, at most
    /// 2 concurrent batches, 50 ms between waves. Requests
    /// outside the caps are coerced, never honoured wider.
    public static let defaultBatchSize = 8
    public static let maxBatchSize = 8
    public static let defaultMaxConcurrentBatches = 2
    public static let maxConcurrentBatches = 2
    public static let defaultBatchDelayMs = 50

    public static func effectiveBatchSize(requested: Int) -> Int {
        min(max(requested, 1), maxBatchSize)
    }
    public static func effectiveConcurrency(requested: Int) -> Int {
        min(max(requested, 1), maxConcurrentBatches)
    }

    /// Android start guards: connected, FetchInventory-
    /// Descendents2 capability present, not already active.
    public static func shouldStart(connected: Bool,
                                   hasFetchDescendentsCap: Bool,
                                   alreadyActive: Bool) -> Bool {
        connected && hasFetchDescendentsCap && !alreadyActive
    }

    /// Priority: Inbox (50) first, Current Outfit (46)
    /// second, ordinary folders, Trash (14 / in Trash) last;
    /// name order inside a band. Loaded and already-attempted
    /// folders are excluded (attempted prevents retry loops
    /// on failed batches within one crawl).
    public static func unloadedFolderIds(state: MacInventoryState,
                                         attempted: Set<String>) -> [String] {
        state.folders.values
            .filter { !state.loaded.contains($0.id) && !attempted.contains($0.id) }
            .sorted { a, b in
                func band(_ f: MacInventoryFolder) -> Int {
                    if f.typeDefault == MacInventoryTabsPolicy473.ftInbox { return 0 }
                    if f.typeDefault == MacInventoryTabsPolicy473.ftCurrentOutfit { return 1 }
                    if state.isFolderInTrash(f.id)
                        || f.typeDefault == macTrashTypeDefault { return 3 }
                    return 2
                }
                let (ba, bb) = (band(a), band(b))
                if ba != bb { return ba < bb }
                return a.name.lowercased() < b.name.lowercased()
            }
            .map { $0.id }
    }

    /// One wave: chunk unloaded ids by effective batch size,
    /// keep at most effective-concurrency batches.
    public static func waveBatches(state: MacInventoryState,
                                   attempted: Set<String>,
                                   batchSize: Int = defaultBatchSize,
                                   maxConcurrent: Int = defaultMaxConcurrentBatches)
        -> [[String]] {
        let ids = unloadedFolderIds(state: state, attempted: attempted)
        let size = effectiveBatchSize(requested: batchSize)
        var batches: [[String]] = []
        var i = 0
        while i < ids.count {
            batches.append(Array(ids[i..<min(i + size, ids.count)]))
            i += size
        }
        return Array(batches.prefix(effectiveConcurrency(requested: maxConcurrent)))
    }

    public static func progress(state: MacInventoryState,
                                isCrawling: Bool) -> MacInventoryCrawlProgress473 {
        MacInventoryCrawlProgress473(
            isCrawling: isCrawling,
            loadedFolders: state.loaded.count,
            totalFolders: state.folders.count,
            indexedItems: MacInventoryTabsPolicy473
                .totalLoadedItemCount(state: state))
    }

    /// Stop is unconditional and idempotent: teardown,
    /// leaving/closing the inventory window, disconnect, or
    /// manual stop all land on isCrawling = false with the
    /// counts as they stand (Android stopInventoryCrawl +
    /// teardown hook + DisposableEffect on leaving screen;
    /// macOS: window close / scope leave, per window).
    public static func stoppedProgress(state: MacInventoryState,
                                       reason: MacInventoryCrawlStopReason473)
        -> MacInventoryCrawlProgress473 {
        _ = reason
        return progress(state: state, isCrawling: false)
    }
}

/// Per-window crawl lifecycle (multi-window macOS: each
/// inventory window owns its crawl; closing/leaving that
/// window stops only its own — Android DisposableEffect,
/// translated). Pure state; fetching is session-owed.
public struct MacInventoryCrawlLifecycle473: Equatable {
    public private(set) var isActive: Bool
    public private(set) var attempted: Set<String>
    public private(set) var lastStopReason: MacInventoryCrawlStopReason473?

    public init() {
        isActive = false
        attempted = []
        lastStopReason = nil
    }

    /// Returns true when the crawl actually started.
    public mutating func start(connected: Bool,
                               hasFetchDescendentsCap: Bool) -> Bool {
        guard MacInventoryCrawlerPolicy473.shouldStart(
            connected: connected,
            hasFetchDescendentsCap: hasFetchDescendentsCap,
            alreadyActive: isActive) else { return false }
        isActive = true
        attempted = []
        lastStopReason = nil
        return true
    }

    /// Next wave to fetch, recording its folders attempted;
    /// empty wave completes the crawl.
    public mutating func nextWave(state: MacInventoryState,
                                  batchSize: Int = MacInventoryCrawlerPolicy473.defaultBatchSize,
                                  maxConcurrent: Int = MacInventoryCrawlerPolicy473.defaultMaxConcurrentBatches)
        -> [[String]] {
        guard isActive else { return [] }
        let wave = MacInventoryCrawlerPolicy473.waveBatches(
            state: state, attempted: attempted,
            batchSize: batchSize, maxConcurrent: maxConcurrent)
        if wave.isEmpty {
            stop(reason: .completed)
            return []
        }
        for batch in wave { attempted.formUnion(batch) }
        return wave
    }

    public mutating func stop(reason: MacInventoryCrawlStopReason473) {
        isActive = false
        lastStopReason = reason
    }
}

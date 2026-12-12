import Foundation

// Mirror cycle 499 (macOS) — Android PR #280 "Add inline
// Recent tab, asset-type filter chips, and Give to resident
// sheet" (merge ef4e9a3c, head 96f4ae43, base d92d55df,
// 14 files +1459/-271; merge-vs-first-parent 7 files),
// read exactly via PAT gh.py + gh_file.py at the merge.
// Origin semantics: InventoryViewMode All/Recent inline
// toggle; RecentTimeWindow Since login/24h/7d/30d with
// cutoffEpochSec (loginTimestampSec set on connect,
// cleared on teardown); InventorySortOrder NAME_ASC /
// NEWEST_FIRST (A-Z / Newest); nine multi-select asset-
// type chips Clothing5 Object6 Landmark3 Notecard7
// Texture0 Animation20 Gesture21 Script10 Sound1;
// InventoryState.unloadedFolderCount / filterAndSortItems
// / recentItems / searchItems(assetTypes, sortOrder);
// formatRelativeAge; canGive/isNoCopy capabilities;
// Give sheet (resident suggestions nearby/friends/
// directory/UUID, no-copy destructive confirm) over
// ViewerSession.giveInventoryItem: ImprovedInstantMessage
// INVENTORY_OFFERED, encodeInventoryOfferBucket(assetType,
// itemId), PERM_TRANSFER 0x2000 / PERM_COPY 0x8000, links
// and Trash excluded, no-copy removed locally after send.
// RLVa @showinv lock preserved; unloaded-folders indicator
// with manual refresh, zero background crawl; Recent rows
// show folder breadcrumb + relative age.
//
// Credited, not duplicated: cycle-473 scope tabs
// (All/Recent/Worn/Inbox), single asset-family filter,
// permission chips, share guards + bucket type; cycle-420
// resolveItem/effectiveAssetType; MacInventoryState
// children/search/trash/breadcrumb. This file adds only
// the #280 gap: inline view mode, time windows + login
// cutoff, nine multi-select chips, sort order, unloaded
// count/indicator, relative age, Recent row plan, and
// the Give-specific decision + post-send transition.
//
// macOS translation (DIFFERENT PARAMETERS RULE): toolbar
// segmented All/Recent per inventory window (multi-window
// state keyed by window), filter menu/popover with
// checkmarked chips, Table column sort (A-Z/Newest),
// context-menu + menu-bar "Give to Resident..." opening a
// desktop sheet/dialog, keyboard type-select + Escape
// clears filters, Return confirms, Cmd-Shift-G Give.
// Never Android's bottom sheet / phone chip row, never an
// iOS copy. Wire sending is base/session-owed; intents
// stop at the shell boundary. UNVERIFIED-ON-APPLE.

public enum MacInventoryViewMode499: String, CaseIterable, Equatable {
    case all = "All"
    case recent = "Recent"
    public var label: String { rawValue }
    public var menuCommandId: String {
        self == .all ? "inventory.view.all" : "inventory.view.recent"
    }
}

public enum MacRecentTimeWindow499: String, CaseIterable, Equatable {
    case sinceLogin = "Since login"
    case last24h = "24h"
    case last7d = "7d"
    case last30d = "30d"
    public var label: String { rawValue }
    public var durationSeconds: Int64? {
        switch self {
        case .sinceLogin: return nil
        case .last24h: return 86_400
        case .last7d: return 7 * 86_400
        case .last30d: return 30 * 86_400
        }
    }
    /// Android cutoff, defects fixed: a missing login
    /// timestamp yields nil (unknown) instead of 0, which
    /// silently turned "Since login" into all-time; the
    /// result is clamped to [0, Int32.max] as Android's
    /// Int return, and negative clock values sanitise.
    public func cutoffEpochSec(nowEpochSec: Int64,
                               loginEpochSec: Int64?) -> Int64? {
        let raw: Int64
        if let dur = durationSeconds {
            raw = max(0, max(0, nowEpochSec) - dur)
        } else {
            guard let login = loginEpochSec else { return nil }
            raw = max(0, login)
        }
        return min(raw, Int64(Int32.max))
    }
}

public enum MacInventorySortOrder499: String, CaseIterable, Equatable {
    case nameAsc = "A-Z"
    case newestFirst = "Newest"
    public var label: String { rawValue }
    /// Android sort + id tiebreak (Android ties fell back
    /// to dictionary/iteration order — nondeterministic).
    public func sort(_ items: [MacInventoryItem]) -> [MacInventoryItem] {
        items.sorted { a, b in
            switch self {
            case .nameAsc:
                let (x, y) = (a.name.lowercased(), b.name.lowercased())
                return x != y ? x < y : a.id < b.id
            case .newestFirst:
                if a.creationDate != b.creationDate {
                    return a.creationDate > b.creationDate
                }
                let (x, y) = (a.name.lowercased(), b.name.lowercased())
                return x != y ? x < y : a.id < b.id
            }
        }
    }
}

public struct MacAssetTypeChip499: Equatable {
    public let label: String
    public let assetType: Int
    public init(label: String, assetType: Int) {
        self.label = label; self.assetType = assetType
    }
}

public enum MacInventoryRecentGive499 {
    /// Android ASSET_TYPE_FILTER_CHIPS, exact order/types.
    /// Note the origin's narrowness is kept as semantics:
    /// Clothing is 5 only (not body part 13), Object is 6
    /// only (not mesh 49) — widening would diverge from
    /// the shared filter contract; recorded in the doc.
    public static let assetTypeChips: [MacAssetTypeChip499] = [
        .init(label: "Clothing", assetType: 5),
        .init(label: "Object", assetType: 6),
        .init(label: "Landmark", assetType: 3),
        .init(label: "Notecard", assetType: 7),
        .init(label: "Texture", assetType: 0),
        .init(label: "Animation", assetType: 20),
        .init(label: "Gesture", assetType: 21),
        .init(label: "Script", assetType: 10),
        .init(label: "Sound", assetType: 1),
    ]

    public static func toggleChip(_ selected: Set<Int>,
                                  assetType: Int) -> Set<Int> {
        var s = selected
        if s.contains(assetType) { s.remove(assetType) }
        else { s.insert(assetType) }
        return s
    }

    /// Known skeleton folders whose contents are unloaded.
    public static func unloadedFolderCount(
        state: MacInventoryState) -> Int {
        state.folders.keys.filter { !state.loaded.contains($0) }.count
    }

    public struct UnloadedIndicator499: Equatable {
        public let visible: Bool
        public let text: String?
        public let refreshCommandId: String
        public let backgroundCrawl: Bool
    }

    /// Indicator shows only where incompleteness can hide
    /// results (Recent / global search / type-filtered),
    /// Android's condition; manual refresh only.
    public static func unloadedIndicator(
        count: Int, isRecentView: Bool, isGlobalSearch: Bool,
        hasTypeFilter: Bool) -> UnloadedIndicator499 {
        let show = count > 0
            && (isRecentView || isGlobalSearch || hasTypeFilter)
        let text = show
            ? (count == 1
                ? "1 folder not loaded yet"
                : "\(count) folders not loaded yet")
            : nil
        return UnloadedIndicator499(
            visible: show, text: text,
            refreshCommandId: "inventory.refreshUnloaded",
            backgroundCrawl: false)
    }

    /// Android recentItems, defects fixed: links excluded
    /// (core recentItems included them while the tab path
    /// excluded them — inconsistent), unknown cutoff
    /// (nil) yields no claim of recency, dedupe by id,
    /// Trash excluded, effective (link-resolved) type
    /// matching, name/description query.
    public static func recentItems(
        state: MacInventoryState, cutoffEpochSec: Int64?,
        selectedAssetTypes: Set<Int> = [], query: String = "",
        sortOrder: MacInventorySortOrder499 = .newestFirst)
        -> [MacInventoryItem] {
        guard let cutoff = cutoffEpochSec else { return [] }
        let q = query.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        var out: [MacInventoryItem] = []
        for list in state.items.values {
            for item in list {
                guard seen.insert(item.id).inserted else { continue }
                if item.isLink || state.isItemInTrash(item) { continue }
                if cutoff > 0
                    && Int64(item.creationDate) < cutoff { continue }
                if !selectedAssetTypes.isEmpty
                    && !selectedAssetTypes.contains(
                        state.effectiveAssetType(item)) { continue }
                if !q.isEmpty
                    && item.name.range(of: q,
                        options: .caseInsensitive) == nil
                    && item.description.range(of: q,
                        options: .caseInsensitive) == nil { continue }
                out.append(item)
            }
        }
        return sortOrder.sort(out)
    }

    public struct VisibleEntries499: Equatable {
        public let isGlobalSearch: Bool
        public let folders: [MacInventoryFolder]
        public let items: [MacInventoryItem]
        public let isRecentView: Bool
        public let unloadedFolderCount: Int
    }

    /// Android resolveVisibleEntries(viewMode:) exact
    /// shape: Recent = flat items, no folders; All+blank =
    /// direct children (folders hidden under a type
    /// filter); All+query = global search, Trash excluded
    /// unless includeTrash.
    public static func resolveVisibleEntries(
        state: MacInventoryState, currentFolderId: String,
        query: String, viewMode: MacInventoryViewMode499,
        selectedAssetTypes: Set<Int> = [],
        cutoffEpochSec: Int64? = 0,
        sortOrder: MacInventorySortOrder499 = .nameAsc,
        includeTrash: Bool = false) -> VisibleEntries499 {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let unloaded = unloadedFolderCount(state: state)
        if viewMode == .recent {
            return VisibleEntries499(
                isGlobalSearch: false, folders: [],
                items: recentItems(
                    state: state, cutoffEpochSec: cutoffEpochSec,
                    selectedAssetTypes: selectedAssetTypes,
                    query: trimmed, sortOrder: sortOrder),
                isRecentView: true, unloadedFolderCount: unloaded)
        }
        func typeOK(_ item: MacInventoryItem) -> Bool {
            selectedAssetTypes.isEmpty
                || selectedAssetTypes.contains(
                    state.effectiveAssetType(item))
        }
        if trimmed.isEmpty {
            return VisibleEntries499(
                isGlobalSearch: false,
                folders: selectedAssetTypes.isEmpty
                    ? state.children(currentFolderId) : [],
                items: sortOrder.sort(
                    (state.items[currentFolderId] ?? []).filter(typeOK)),
                isRecentView: false, unloadedFolderCount: unloaded)
        }
        var seen = Set<String>()
        var matched: [MacInventoryItem] = []
        for list in state.items.values {
            for item in list {
                if !includeTrash && state.isItemInTrash(item) { continue }
                guard typeOK(item) else { continue }
                let hit = item.name.range(of: trimmed,
                        options: .caseInsensitive) != nil
                    || item.description.range(of: trimmed,
                        options: .caseInsensitive) != nil
                if hit && seen.insert(item.id).inserted {
                    matched.append(item)
                }
            }
        }
        return VisibleEntries499(
            isGlobalSearch: true,
            folders: selectedAssetTypes.isEmpty
                ? state.searchFolders(trimmed) : [],
            items: sortOrder.sort(matched),
            isRecentView: false, unloadedFolderCount: unloaded)
    }

    /// Android formatRelativeAge thresholds exact; future
    /// dates beyond a 5-minute clock skew return nil
    /// instead of Android's misleading "Just now".
    public static func formatRelativeAge(
        creationDateSec: Int64, nowEpochSec: Int64) -> String? {
        if creationDateSec <= 0 { return nil }
        if creationDateSec > nowEpochSec + 300 { return nil }
        let diff = max(0, nowEpochSec - creationDateSec)
        switch diff {
        case ..<60: return "Just now"
        case ..<3_600: return "\(diff / 60)m ago"
        case ..<86_400: return "\(diff / 3_600)h ago"
        case ..<(30 * 86_400): return "\(diff / 86_400)d ago"
        default: return "\(diff / (30 * 86_400))mo ago"
        }
    }

    public struct RecentRow499: Equatable {
        public let title: String
        public let breadcrumb: String
        public let ageLabel: String?
        public let subtitle: String
    }

    public static func recentRow(
        state: MacInventoryState, item: MacInventoryItem,
        nowEpochSec: Int64) -> RecentRow499 {
        let crumb = state.folderBreadcrumb(item.parentId)
        let age = formatRelativeAge(
            creationDateSec: Int64(item.creationDate),
            nowEpochSec: nowEpochSec)
        return RecentRow499(
            title: item.name.trimmingCharacters(
                in: .whitespaces).isEmpty ? "Untitled item" : item.name,
            breadcrumb: crumb, ageLabel: age,
            subtitle: age.map { "\(crumb) · \($0)" } ?? crumb)
    }

    // MARK: - Give to resident

    public static func canGive(state: MacInventoryState,
                               item: MacInventoryItem) -> Bool {
        !state.isItemInTrash(item) && !item.isLink
            && MacInventoryPermissions473.canOwnerTransfer(item)
    }

    public static func isNoCopy(_ item: MacInventoryItem) -> Bool {
        !MacInventoryPermissions473.canOwnerCopy(item)
    }

    public enum GiveDecision499: Equatable {
        /// Session layer sends ImprovedInstantMessage with
        /// dialog INVENTORY_OFFERED (4), sessionIdForIm =
        /// item id, text = item name, binary bucket =
        /// encodeInventoryOfferBucket(bucketAssetType,
        /// itemId) — base-owned encoding, not invented here.
        case allowed(bucketAssetType: Int, dialog: Int,
                     sessionIdForIm: String, text: String,
                     requiresNoCopyConfirm: Bool,
                     removeLocallyAfterSuccessfulSend: Bool)
        case blocked(reason: String)
    }

    /// Android giveInventoryItem guard order/messages,
    /// plus the connected gate it enforces first. Defect
    /// fixed: no-copy local removal is planned only
    /// AFTER a successful send (Android removed it
    /// unconditionally after queueing, no rollback).
    public static func giveDecision(
        state: MacInventoryState, item: MacInventoryItem,
        recipientId: String, selfId: String,
        connected: Bool) -> GiveDecision499 {
        if !connected {
            return .blocked(reason: "Not connected to a simulator.")
        }
        if recipientId.isEmpty
            || recipientId == MacInventoryItem.nullUuid
            || recipientId == selfId {
            return .blocked(
                reason: "Choose another resident to receive this item.")
        }
        if item.isLink {
            return .blocked(reason:
                "Inventory links cannot be given to another resident.")
        }
        if !MacInventoryPermissions473.canOwnerTransfer(item) {
            return .blocked(reason:
                "This item does not have transfer permission.")
        }
        if state.isItemInTrash(item) {
            return .blocked(reason:
                "Move this item out of Trash before giving it.")
        }
        return .allowed(
            bucketAssetType: item.assetType, dialog: 4,
            sessionIdForIm: item.id, text: item.name,
            requiresNoCopyConfirm: isNoCopy(item),
            removeLocallyAfterSuccessfulSend: isNoCopy(item))
    }

    /// Pure post-send transition: removes the item from
    /// every folder list only when the send succeeded and
    /// the item is no-copy; copyable items stay.
    public static func applyingSuccessfulGive(
        state: MacInventoryState, item: MacInventoryItem,
        sendSucceeded: Bool) -> MacInventoryState {
        guard sendSucceeded && isNoCopy(item) else { return state }
        var items = state.items
        for key in items.keys {
            items[key] = items[key]?.filter { $0.id != item.id }
        }
        return MacInventoryState(rootId: state.rootId,
            folders: state.folders, items: items,
            loaded: state.loaded)
    }

    public struct ResidentSuggestion499: Equatable {
        public let id: String
        public let name: String
        public let source: String  // nearby|friend|directory|uuid
        public init(id: String, name: String, source: String) {
            self.id = id; self.name = name; self.source = source
        }
    }

    /// Suggestion plan (PR body order: nearby, friends,
    /// directory, UUID fallback): self/null excluded,
    /// deduped by id first-wins, query filters name,
    /// a bare UUID query yields the uuid fallback row,
    /// capped. Directory search itself is session-owed.
    public static func residentSuggestions(
        nearby: [ResidentSuggestion499],
        friends: [ResidentSuggestion499],
        directory: [ResidentSuggestion499],
        query: String, selfId: String, cap: Int = 20)
        -> [ResidentSuggestion499] {
        let q = query.trimmingCharacters(in: .whitespaces)
        var seen = Set<String>()
        var out: [ResidentSuggestion499] = []
        for cand in nearby + friends + directory {
            if cand.id.isEmpty || cand.id == selfId
                || cand.id == MacInventoryItem.nullUuid { continue }
            if !q.isEmpty && cand.name.range(of: q,
                    options: .caseInsensitive) == nil { continue }
            if seen.insert(cand.id).inserted { out.append(cand) }
            if out.count >= max(0, cap) { return out }
        }
        if UUID(uuidString: q) != nil && q != selfId
            && seen.insert(q).inserted && out.count < max(0, cap) {
            out.append(ResidentSuggestion499(
                id: q, name: q, source: "uuid"))
        }
        return out
    }

    /// RLVa @showinv lock: inventory hidden, emergency
    /// release stays reachable (Android exact message).
    public struct ShowInvLock499: Equatable {
        public let locked: Bool
        public let message: String?
        public let emergencyReleaseReachable: Bool
    }

    public static func showInvLock(restricted: Bool) -> ShowInvLock499 {
        ShowInvLock499(
            locked: restricted,
            message: restricted
                ? "Inventory is locked by an active RLVa restriction (@showinv)."
                : nil,
            emergencyReleaseReachable: true)
    }

    /// Per-window desktop state (multi-window: each
    /// inventory window keeps its own mode/filters).
    public struct WindowState499: Equatable {
        public var viewMode: MacInventoryViewMode499 = .all
        public var window: MacRecentTimeWindow499 = .last7d
        public var selectedAssetTypes: Set<Int> = []
        public var sortOrder: MacInventorySortOrder499 = .nameAsc
        public init() {}
        public mutating func escapeClearsFilters() {
            selectedAssetTypes = []
        }
    }
}

import Foundation
import SwiftUI

// MARK: - Inventory share picker (mirror cycle 677, macOS leg)
//
// Origin: Android 59167024..400e4663, PR #1178 (8621cc13) —
// shared inventory share picker opened from 1-to-1 IM,
// resident profiles, and friends; the gradle/CI half of the
// range (PR #1189) is Android-only. Apple 60772092..7073195e
// is a 62-commit Stitch train in the iOS repo (incl. Find
// Original); nothing is copied from it (repo rule) — Find
// Original mac stays queued, not faked.
//
// Contract mirrored from InventorySharePickerLogic +
// InventoryActionLogic.shareValidationError/capabilitiesFor:
// picker opens only connected, to a non-null, non-self
// recipient; blank query browses the current folder, a
// non-blank query searches all loaded folders (root
// excluded) by name and items by name/description, both
// case-insensitively, name-sorted; items share only when
// transferable, non-link, outside Trash / Current Outfit /
// Library, with a no-copy confirm flag; folders share only
// when unprotected, outside Trash/COF/Library, with no
// link or non-transferable descendant, flagging no-copy
// descendants and unloaded subtrees.
//
// macOS translation, never an Android bottom-sheet copy: a
// resizable desktop sheet with a search field (Return
// shares the first shareable row, Esc cancels), mouse
// double-click / Share button per row, blocked rows shown
// disabled with their reason (never hidden), and a
// destructive-style no-copy confirmation before dispatch.
// Dispatch stops at callbacks — the session adapter owns
// the INVENTORY_OFFERED send. UNVERIFIED-ON-APPLE.

public struct MacShareCandidateEvaluation677: Equatable {
    public var canShare: Bool
    public var requiresNoCopyConfirm: Bool
    public var hasUnloadedSubtree: Bool
    public var blockedReason: String?

    public init(canShare: Bool, requiresNoCopyConfirm: Bool,
                hasUnloadedSubtree: Bool,
                blockedReason: String?) {
        self.canShare = canShare
        self.requiresNoCopyConfirm = requiresNoCopyConfirm
        self.hasUnloadedSubtree = hasUnloadedSubtree
        self.blockedReason = blockedReason
    }

    static func blocked(_ reason: String)
        -> MacShareCandidateEvaluation677 {
        MacShareCandidateEvaluation677(
            canShare: false, requiresNoCopyConfirm: false,
            hasUnloadedSubtree: false, blockedReason: reason)
    }
}

public struct MacShareVisibleEntries677: Equatable {
    public var isGlobalSearch: Bool
    public var folders: [MacInventoryFolder]
    public var items: [MacInventoryItem]
}

public enum MacInventorySharePicker677 {
    public static let trashTypeDefault = 14
    public static let currentOutfitTypeDefault = 46

    public static func canOpenForRecipient(
        isConnected: Bool, selfId: String?,
        recipientId: String
    ) -> Bool {
        isConnected
            && recipientId != MacInventoryItem.nullUuid
            && recipientId != selfId
    }

    public static func filterEntries(
        state: MacInventoryState, currentFolderId: String,
        query: String
    ) -> MacShareVisibleEntries677 {
        let trimmed = query.trimmingCharacters(
            in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return MacShareVisibleEntries677(
                isGlobalSearch: false,
                folders: state.children(currentFolderId),
                items: (state.items[currentFolderId] ?? [])
                    .sorted {
                        $0.name.lowercased()
                            < $1.name.lowercased()
                    })
        }
        let needle = trimmed.lowercased()
        let folders = state.folders.values
            .filter {
                $0.id != state.rootId
                    && $0.name.lowercased().contains(needle)
            }
            .sorted {
                $0.name.lowercased() < $1.name.lowercased()
            }
        let items = state.items.values.flatMap { $0 }
            .filter {
                $0.name.lowercased().contains(needle)
                    || $0.description.lowercased()
                        .contains(needle)
            }
            .sorted {
                $0.name.lowercased() < $1.name.lowercased()
            }
        return MacShareVisibleEntries677(
            isGlobalSearch: true, folders: folders,
            items: items)
    }

    /// Ancestor folder ids of `folderId`, itself included,
    /// cycle-safe.
    static func ancestorIds(
        state: MacInventoryState, folderId: String
    ) -> [String] {
        var result: [String] = []
        var seen = Set<String>()
        var current: String? = folderId
        while let id = current, seen.insert(id).inserted {
            result.append(id)
            current = state.folders[id]?.parentId
        }
        return result
    }

    static func ancestorBlock(
        state: MacInventoryState, folderId: String,
        libraryRootId: String?, isItem: Bool
    ) -> String? {
        let ancestors = ancestorIds(
            state: state, folderId: folderId)
        if let libraryRootId,
           ancestors.contains(libraryRootId) {
            return isItem
                ? "Library items cannot be shared directly. "
                    + "Copy the item to your inventory first."
                : "Library folders cannot be shared directly."
        }
        for id in ancestors {
            guard let folder = state.folders[id]
            else { continue }
            if folder.typeDefault == trashTypeDefault {
                return isItem
                    ? "Move this item out of Trash before "
                        + "sharing it."
                    : "Move this folder out of Trash before "
                        + "sharing it."
            }
            if folder.typeDefault
                == currentOutfitTypeDefault {
                return isItem
                    ? "Items in Current Outfit cannot be "
                        + "shared directly."
                    : "Current Outfit folders cannot be "
                        + "shared."
            }
        }
        return nil
    }

    public static func evaluateItem(
        state: MacInventoryState, item: MacInventoryItem,
        libraryRootId: String? = nil
    ) -> MacShareCandidateEvaluation677 {
        if let reason = ancestorBlock(
            state: state, folderId: item.parentId,
            libraryRootId: libraryRootId, isItem: true) {
            return .blocked(reason)
        }
        if item.isLink {
            return .blocked(
                "Inventory links cannot be shared directly.")
        }
        if !MacInventoryPermissions473
            .canOwnerTransfer(item) {
            return .blocked("This item is not transferable.")
        }
        return MacShareCandidateEvaluation677(
            canShare: true,
            requiresNoCopyConfirm:
                !MacInventoryPermissions473
                    .canOwnerCopy(item),
            hasUnloadedSubtree: false, blockedReason: nil)
    }

    public static func evaluateFolder(
        state: MacInventoryState,
        folder: MacInventoryFolder,
        libraryRootId: String? = nil
    ) -> MacShareCandidateEvaluation677 {
        if let reason = ancestorBlock(
            state: state, folderId: folder.id,
            libraryRootId: libraryRootId, isItem: false) {
            return .blocked(reason)
        }
        if folder.id == state.rootId
            || folder.isProtectedDefault {
            return .blocked(
                "System folders cannot be shared.")
        }
        var hasNoCopy = false
        var hasUnloaded = false
        for fid in state.subtreeFolderIds(folder.id) {
            if !state.loaded.contains(fid) {
                hasUnloaded = true
            }
            for item in state.items[fid] ?? [] {
                if item.isLink {
                    return .blocked(
                        "Folders containing inventory links "
                            + "cannot be shared directly.")
                }
                if !MacInventoryPermissions473
                    .canOwnerTransfer(item) {
                    return .blocked(
                        "Folders containing "
                            + "non-transferable items cannot "
                            + "be shared.")
                }
                if !MacInventoryPermissions473
                    .canOwnerCopy(item) {
                    hasNoCopy = true
                }
            }
        }
        return MacShareCandidateEvaluation677(
            canShare: true,
            requiresNoCopyConfirm: hasNoCopy,
            hasUnloadedSubtree: hasUnloaded,
            blockedReason: nil)
    }
}

/// Desktop share sheet: search field + row list. The host
/// presents it from IM / profile / friends surfaces and
/// owns the actual offer send via the callbacks.
public struct MacInventorySharePickerSheet677: View {
    public var recipientName: String
    public var state: MacInventoryState
    public var libraryRootId: String?
    public var onShareItem: (MacInventoryItem) -> Void
    public var onShareFolder: (MacInventoryFolder) -> Void
    public var onCancel: () -> Void

    @State private var query = ""
    @State private var currentFolderId: String
    @State private var pendingNoCopyName: String?
    @State private var pendingAction: (() -> Void)?

    public init(
        recipientName: String, state: MacInventoryState,
        libraryRootId: String? = nil,
        onShareItem: @escaping (MacInventoryItem) -> Void,
        onShareFolder:
            @escaping (MacInventoryFolder) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.recipientName = recipientName
        self.state = state
        self.libraryRootId = libraryRootId
        self.onShareItem = onShareItem
        self.onShareFolder = onShareFolder
        self.onCancel = onCancel
        _currentFolderId = State(
            initialValue: state.rootId ?? "")
    }

    private var entries: MacShareVisibleEntries677 {
        MacInventorySharePicker677.filterEntries(
            state: state, currentFolderId: currentFolderId,
            query: query)
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Share with \(recipientName)")
                .font(.headline)
            TextField("Search inventory", text: $query)
                .textFieldStyle(.roundedBorder)
                .onSubmit { shareFirstShareable() }
            List {
                ForEach(entries.folders) { folder in
                    folderRow(folder)
                }
                ForEach(entries.items) { item in
                    itemRow(item)
                }
            }
            .frame(minHeight: 280)
            HStack {
                if !entries.isGlobalSearch,
                   currentFolderId != state.rootId,
                   let parent = state.folders[
                       currentFolderId]?.parentId {
                    Button("Back") {
                        currentFolderId = parent
                    }
                }
                Spacer()
                Button("Cancel", role: .cancel) {
                    onCancel()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(minWidth: 480, minHeight: 420)
        .alert(
            "Share no-copy content?",
            isPresented: Binding(
                get: { pendingNoCopyName != nil },
                set: { if !$0 { pendingNoCopyName = nil } })
        ) {
            Button("Cancel", role: .cancel) {
                pendingAction = nil
            }
            Button("Share", role: .destructive) {
                pendingAction?()
                pendingAction = nil
            }
        } message: {
            Text(
                "\(pendingNoCopyName ?? "") contains "
                    + "no-copy content. Sharing moves it "
                    + "out of your inventory.")
        }
    }

    @ViewBuilder
    private func folderRow(
        _ folder: MacInventoryFolder
    ) -> some View {
        let eval = MacInventorySharePicker677
            .evaluateFolder(
                state: state, folder: folder,
                libraryRootId: libraryRootId)
        HStack {
            Image(systemName: "folder")
            VStack(alignment: .leading) {
                Text(folder.name)
                if let reason = eval.blockedReason {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if eval.hasUnloadedSubtree {
                    Text("Some contents not loaded yet")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Open") { currentFolderId = folder.id }
            Button("Share") {
                dispatch(
                    name: folder.name, eval: eval) {
                        onShareFolder(folder)
                    }
            }
            .disabled(!eval.canShare)
        }
        .opacity(eval.canShare ? 1 : 0.55)
    }

    @ViewBuilder
    private func itemRow(
        _ item: MacInventoryItem
    ) -> some View {
        let eval = MacInventorySharePicker677.evaluateItem(
            state: state, item: item,
            libraryRootId: libraryRootId)
        HStack {
            Image(systemName: "doc")
            VStack(alignment: .leading) {
                Text(item.name)
                if let reason = eval.blockedReason {
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Share") {
                dispatch(name: item.name, eval: eval) {
                    onShareItem(item)
                }
            }
            .disabled(!eval.canShare)
        }
        .opacity(eval.canShare ? 1 : 0.55)
        .onTapGesture(count: 2) {
            if eval.canShare {
                dispatch(name: item.name, eval: eval) {
                    onShareItem(item)
                }
            }
        }
    }

    private func dispatch(
        name: String,
        eval: MacShareCandidateEvaluation677,
        action: @escaping () -> Void
    ) {
        if eval.requiresNoCopyConfirm {
            pendingNoCopyName = name
            pendingAction = action
        } else {
            action()
        }
    }

    private func shareFirstShareable() {
        for item in entries.items {
            let eval = MacInventorySharePicker677
                .evaluateItem(
                    state: state, item: item,
                    libraryRootId: libraryRootId)
            if eval.canShare {
                dispatch(name: item.name, eval: eval) {
                    onShareItem(item)
                }
                return
            }
        }
    }
}

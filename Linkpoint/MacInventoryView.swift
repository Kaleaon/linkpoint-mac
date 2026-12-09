import SwiftUI

// MARK: - AISv3 inventory mutations + item actions (PR #15)
//
// The macOS inventory workspace: a resizable desktop window with
// a folder source list and a contents detail list (the trunk's
// `InventoryScreen`, merge e2a91ee2, translated to macOS
// parameters — see MacInventory.swift). Keyboard-first: ⌘F
// focuses search, ⌘N creates a folder, Return opens the focused
// row, Escape dismisses dialogs and clears search; actions live
// in right-click context menus and in each row's More menu, not a
// bottom sheet. Dialogs (create / rename / move / delete confirm
// / landmark confirm) are macOS alerts and sheets; the notecard
// reader is a sheet with selectable text and SLurl teleport chips.
//
// Filter tabs + favourites (mirror cycle 140, pc `be19cf5b`
// slice 3 — Firestorm's filter tabs + the official viewer's
// Favourites): a segmented control under the search field
// filters by asset family or to starred items only; starring
// is a row in the item's action menu, and starred rows carry a
// "★ " prefix. See `docs/INVENTORY-FAVOURITES-FILTER-TABS-MACOS.md`.
//
// D83-5 (this cycle's uniform rule): rows whose base verb exists
// are live; rows whose base verb is missing are shown DISABLED
// with the one-line base follow-up reason, never omitted and
// never faked live. The trunk offers Wear / Attach, Wear,
// Activate Gesture, and Empty Trash; the base has no verb for
// any of them yet (F83-B2, F83-B4, F83-B5, F83-B6), so those rows
// are disabled with their reasons in the menu itself.
//
// Cycle 342 (Android a60b1d1c shopping tools): texture taps
// open the zoomable preview sheet, the inventory header gains
// "New Notecard", the action menu gains "Preview Texture" /
// "Edit Notecard" / "New Notecard Here", and object rows gain
// "Unpack Box" — DISABLED with its C342-B1 reason, same rule.
// The unpack banner sits under the search field (Idle renders
// nothing); the notecard editor's Save is disabled with its
// C342-B2 reason. See docs/INVENTORY-SHOPPING-TOOLS-MACOS.md.

/// The inventory workspace window (the trunk's `InventoryScreen`
/// in macOS parameters).
public struct MacInventoryView: View {
    @ObservedObject var adapter: MacInventorySessionAdapter
    /// The app-level SLurl handler: notecard SLurl chips set its
    /// `pendingTeleportPrompt`, and the app's existing confirm
    /// sheet asks before teleporting (the trunk's
    /// `pendingTeleportPrompt` pair).
    var slurlDeepLink: MacSlurlDeepLinkHandler?

    @FocusState private var searchFocused: Bool
    @State private var filterTab: MacInventoryFilterTab = .all
    /// Per-install favourites, loaded once at view creation
    /// (fail-open — a corrupt file means no favourites, never a
    /// broken panel) and saved on every toggle.
    @State private var favouriteIds: Set<String> = MacInventoryFavourites.load()
    @State private var createFolderParentId: String?
    @State private var newFolderName: String = ""
    @State private var renamingTarget: MacInventoryTarget?
    @State private var renameText: String = ""
    @State private var movingTarget: MacInventoryTarget?
    @State private var moveSearchQuery: String = ""
    @State private var confirmPermanentDelete: MacInventoryTarget?
    @State private var confirmLandmarkTeleport: MacInventoryItem?
    @State private var actionError: String?

    public init(adapter: MacInventorySessionAdapter, slurlDeepLink: MacSlurlDeepLinkHandler? = nil) {
        self.adapter = adapter
        self.slurlDeepLink = slurlDeepLink
    }

    private var currentFolderId: String? {
        adapter.path.last ?? adapter.state.rootId
    }

    private var visible: MacInventoryVisibleEntries {
        guard let current = currentFolderId else {
            return MacInventoryVisibleEntries(isGlobalSearch: false, folders: [], items: [])
        }
        // The text query runs first, the tab filter second —
        // the pc's composition in `rebuildTree` (`Inventory.kt`).
        return MacInventoryActionLogic.filterVisibleEntriesByTab(
            state: adapter.state,
            entries: MacInventoryActionLogic.resolveVisibleEntries(
                state: adapter.state, currentFolderId: current, query: adapter.searchQuery),
            tab: filterTab,
            favouriteIds: favouriteIds)
    }

    /// Tab-aware empty-state line (the Favourites tab explains
    /// itself instead of reporting "this folder is empty").
    private var emptyStateText: String {
        if filterTab == .favourites {
            return "No favourites yet — star items from their action menu."
        }
        if filterTab != .all {
            return "Nothing in this folder matches the \(filterTab.label) tab."
        }
        return adapter.searchQuery.trimmingCharacters(in: .whitespaces).isEmpty
            ? "This folder is empty."
            : "No loaded folders or items match \"\(adapter.searchQuery.trimmingCharacters(in: .whitespaces))\"."
    }

    private var isTrash: Bool {
        guard let current = currentFolderId,
              let trashId = adapter.state.trashFolderId() else { return false }
        let folder = adapter.state.folders[current]
        return folder?.typeDefault == macTrashTypeDefault || current == trashId
    }

    public var body: some View {
        NavigationSplitView {
            // Sidebar: the folder tree (root + children, disclosure).
            List {
                if let root = adapter.state.rootId,
                   let rootFolder = adapter.state.folders[root] {
                    MacInventoryFolderTreeRow(
                        folder: rootFolder,
                        state: adapter.state,
                        selectedId: adapter.selectedFolderId,
                        onSelect: { adapter.openFolder($0) })
                } else {
                    Text("The grid sent no inventory.")
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Inventory")
            .frame(minWidth: 220)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                // Header: Up, title, New Folder, Empty Trash.
                HStack {
                    if !adapter.path.isEmpty && !visible.isGlobalSearch {
                        Button("Up") { adapter.goUp() }
                            .help("Go up one folder")
                    }
                    Text(visible.isGlobalSearch ? "Search Results" : (currentFolderId.flatMap { adapter.state.folders[$0]?.name } ?? "Inventory"))
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer()
                    if adapter.mutationBusy {
                        ProgressView()
                            .controlSize(.small)
                            .help("An inventory change is in flight.")
                    }
                    if isTrash && !visible.isGlobalSearch {
                        Button("Empty Trash") { }
                            .disabled(true)
                            .help("Empty Trash needs the core purge verb (base follow-up F83-B2).")
                    } else if !isTrash {
                        Button("New Notecard") {
                            if let folderId = currentFolderId {
                                adapter.openNotecardEditor(mode: .create(folderId: folderId))
                            }
                        }
                        .disabled(adapter.state.rootId == nil || !adapter.isSessionAttached)
                        .help("Create a notecard in the current folder.")
                        Button("New Folder") {
                            newFolderName = ""
                            createFolderParentId = currentFolderId
                        }
                        .keyboardShortcut("n", modifiers: [.command])
                        .disabled(adapter.state.rootId == nil || !adapter.isSessionAttached)
                        .help("Create a folder inside the current folder (⌘N).")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)

                // Search across all loaded folders and items.
                TextField("Search loaded folders & items…", text: $adapter.searchQuery)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                    .help("Search loaded folders & items (⌘F). A non-blank query searches everywhere loaded, not just this folder.")
                    .onSubmit { searchFocused = false }

                // Quick Unpacker progress banner (cycle 342, the
                // trunk's `InventoryUnpackStatusBanner` under its
                // search field): renders nothing while Idle.
                MacInventoryUnpackBanner(
                    state: adapter.unpackProgress,
                    onDismiss: { adapter.dismissUnpackProgress() })

                // Filter tabs (pc `PcInventoryFilterTab` — the
                // segmented control is the macOS translation of
                // the pc's row of toggle buttons; arrow keys move
                // between segments, no mouse needed).
                Picker("Inventory filter", selection: $filterTab) {
                    ForEach(MacInventoryFilterTab.allCases, id: \.self) { tab in
                        Text(tab.label).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
                .help("Filter the inventory by type, or show only favourites (Firestorm filter tabs + the official viewer's Favourites).")

                // Error line (the trunk's polite live-region error)
                // with a Retry button while a folder load has
                // failed (PR #22, e70ddb41: InfoScreens.kt
                // `inventoryLoadAttempt` re-triggers the fetch
                // effect; the adapter keeps the failure sticky in
                // `loadError` because the 1 s poll clears
                // `lastError`). macOS parameters: a button beside
                // the error, ⌘R, not a phone-style retry banner.
                if let error = adapter.loadError ?? adapter.lastError ?? actionError {
                    HStack(alignment: .firstTextBaseline) {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .accessibilityLiveRegion(.polite)
                        if adapter.loadError != nil {
                            Spacer()
                            Button("Retry") {
                                actionError = nil
                                adapter.retryFolderLoad()
                            }
                            .keyboardShortcut("r", modifiers: [.command])
                            .help("Retry loading this folder.")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 4)
                }

                if visible.folders.isEmpty && visible.items.isEmpty && !adapter.mutationBusy {
                    VStack {
                        Spacer()
                        Text(emptyStateText)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(visible.folders) { folder in
                            MacInventoryFolderRow(
                                folder: folder,
                                state: adapter.state,
                                showLocation: visible.isGlobalSearch,
                                onOpen: { adapter.openFolder(folder.id) },
                                actions: { self.actionMenu(for: .folder(folder)) })
                                .contextMenu { self.actionMenu(for: .folder(folder)) }
                        }
                        ForEach(visible.items) { item in
                            MacInventoryItemRow(
                                item: item,
                                state: adapter.state,
                                isFavourite: favouriteIds.contains(item.id),
                                showLocation: visible.isGlobalSearch,
                                onPrimaryTap: { handlePrimaryTap(item) },
                                actions: { self.actionMenu(for: .item(item)) })
                                .contextMenu { self.actionMenu(for: .item(item)) }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Search") { searchFocused = true }
                        .keyboardShortcut("f", modifiers: [.command])
                        .help("Focus the inventory search (⌘F).")
                }
            }
            .frame(minWidth: 480, minHeight: 320)
        }
        .navigationTitle("Inventory")
        // Create Folder dialog.
        .sheet(item: Binding(
            get: { createFolderParentId.map { MacInventoryParentRef(id: $0) } },
            set: { createFolderParentId = $0?.id }
        )) { ref in
            MacInventoryCreateFolderSheet(
                parentName: adapter.state.folders[ref.id]?.name ?? "Inventory",
                name: $newFolderName,
                onCancel: { createFolderParentId = nil },
                onCreate: {
                    let parent = ref.id
                    let name = newFolderName
                    createFolderParentId = nil
                    Task {
                        let result = await adapter.createFolder(parentId: parent, name: name)
                        if case .refused(let reason) = result { actionError = reason }
                    }
                })
        }
        // Rename dialog.
        .sheet(item: $renamingTarget) { target in
            MacInventoryRenameSheet(
                target: target,
                text: $renameText,
                onCancel: { renamingTarget = nil },
                onSave: {
                    let updated = renameText
                    renamingTarget = nil
                    Task {
                        let result = await adapter.rename(target: target, newName: updated)
                        if case .refused(let reason) = result { actionError = reason }
                    }
                })
        }
        // Move destination picker.
        .sheet(item: $movingTarget) { target in
            MacInventoryMoveSheet(
                target: target,
                state: adapter.state,
                query: $moveSearchQuery,
                onCancel: { movingTarget = nil },
                onPick: { dest in
                    movingTarget = nil
                    Task {
                        let result = await adapter.move(target: target, to: dest.id)
                        if case .refused(let reason) = result { actionError = reason }
                    }
                })
        }
        // Permanent deletion confirmation.
        .alert("Delete Permanently?", isPresented: Binding(
            get: { confirmPermanentDelete != nil },
            set: { if !$0 { confirmPermanentDelete = nil } }
        ), presenting: confirmPermanentDelete) { target in
            Button("Delete Permanently", role: .destructive) {
                confirmPermanentDelete = nil
                Task {
                    let result = await adapter.deletePermanently(target: target)
                    if case .refused(let reason) = result { actionError = reason }
                }
            }
            Button("Cancel", role: .cancel) { confirmPermanentDelete = nil }
        } message: { target in
            Text("Permanently delete \"\(target.name)\"? This cannot be undone.")
        }
        // Landmark teleport confirmation.
        .alert("Teleport to Landmark?", isPresented: Binding(
            get: { confirmLandmarkTeleport != nil },
            set: { if !$0 { confirmLandmarkTeleport = nil } }
        ), presenting: confirmLandmarkTeleport) { landmark in
            Button("Teleport") {
                confirmLandmarkTeleport = nil
                let result = adapter.teleportToLandmark(item: landmark)
                if case .refused(let reason) = result { actionError = reason }
            }
            .disabled(landmark.assetId == nil)
            Button("Cancel", role: .cancel) { confirmLandmarkTeleport = nil }
        } message: { landmark in
            if landmark.assetId == nil {
                Text("This landmark has no destination asset ID.")
            } else {
                Text("Confirm to start teleporting to \"\(landmark.name)\".")
            }
        }
        // Notecard reader sheet.
        .sheet(isPresented: Binding(
            get: { adapter.readingNotecard != nil },
            set: { if !$0 { adapter.closeNotecard() } }
        )) {
            if let card = adapter.readingNotecard {
                MacInventoryNotecardReader(
                    item: card,
                    body: adapter.notecardBody,
                    isLoading: adapter.notecardLoading,
                    error: adapter.notecardError,
                    onRetry: { adapter.retryNotecard() },
                    onClose: { adapter.closeNotecard() },
                    onEdit: {
                        let currentBody = adapter.notecardBody ?? ""
                        adapter.closeNotecard()
                        adapter.openNotecardEditor(mode: .edit(item: card, initialText: currentBody))
                    },
                    onTeleportDestination: { dest in
                        adapter.closeNotecard()
                        slurlDeepLink?.pendingTeleportPrompt = dest
                    })
            }
        }
        // Texture preview sheet (cycle 342, the trunk's
        // `InventoryTexturePreviewDialog`).
        .sheet(isPresented: Binding(
            get: { adapter.previewingTexture != nil },
            set: { if !$0 { adapter.closeTexturePreview() } }
        )) {
            if let texItem = adapter.previewingTexture {
                MacInventoryTexturePreview(
                    item: texItem,
                    image: adapter.texturePreviewImage,
                    width: adapter.texturePreviewWidth,
                    height: adapter.texturePreviewHeight,
                    hasAlpha: adapter.texturePreviewHasAlpha,
                    isLoading: adapter.texturePreviewLoading,
                    error: adapter.texturePreviewError,
                    onRetry: { adapter.retryTexturePreview() },
                    onDismiss: { adapter.closeTexturePreview() })
            }
        }
        // Notecard editor sheet (cycle 342, the trunk's
        // `NotecardEditorDialog`). Save stays disabled until
        // the base lands the create/save surface (C342-B2).
        .sheet(isPresented: Binding(
            get: { adapter.notecardEditorMode != nil },
            set: { if !$0 { adapter.closeNotecardEditor() } }
        )) {
            if let mode = adapter.notecardEditorMode {
                MacInventoryNotecardEditor(
                    mode: mode,
                    saveUnavailableReason: "Saving needs the base notecard create/save surface (base follow-up C342-B2).",
                    onSave: nil,
                    onDismiss: { adapter.closeNotecardEditor() })
            }
        }
    }

    // MARK: Actions

    private func handlePrimaryTap(_ item: MacInventoryItem) {
        switch MacInventoryActionLogic.primaryTapDecision(item: item) {
        case .openLandmarkTeleportConfirm:
            confirmLandmarkTeleport = item
        case .openNotecardReader:
            adapter.openNotecard(item: item)
        case .openTexturePreview:
            adapter.requestTexturePreview(item: item)
        case .openActionSheet:
            // The trunk opens a bottom sheet; macOS has no bottom
            // sheets — the row's More menu IS the action surface,
            // so a primary tap on a plain item has nothing further
            // to open. The menu covers every capability the logic
            // reports (vectors pin the coverage).
            break
        }
    }

    /// The shared action menu for a folder or an item (the
    /// trunk's `InventoryActionBottomSheet`, translated): every
    /// capability the logic reports has a row; rows whose base
    /// verb is missing are disabled with the reason — D83-5.
    @ViewBuilder
    private func actionMenu(for target: MacInventoryTarget) -> some View {
        let caps = MacInventoryActionLogic.capabilitiesFor(state: adapter.state, target: target)
        Group {
            if case .item(let item) = target {
                // Starring (the pc's "★ Favourite" button,
                // translated to the row's action menu — the star
                // appears on the row immediately; the set saves
                // on every toggle, per install).
                Button(favouriteIds.contains(item.id) ? "Remove from Favourites" : "Add to Favourites") {
                    favouriteIds = MacInventoryFavourites.toggle(ids: favouriteIds, itemId: item.id)
                    _ = MacInventoryFavourites.save(favouriteIds)
                }
                Divider()
                switch item.assetType {
                case MacInventoryAssetType.landmark:
                    Button("Teleport to Landmark…") {
                        confirmLandmarkTeleport = item
                    }
                case MacInventoryAssetType.notecard:
                    Button("Read Notecard") {
                        adapter.openNotecard(item: item)
                    }
                    Button("Edit Notecard") {
                        adapter.openNotecardEditor(mode: .edit(item: item, initialText: adapter.notecardBody ?? ""))
                    }
                case MacInventoryAssetType.texture:
                    Button("Preview Texture") {
                        adapter.requestTexturePreview(item: item)
                    }
                case MacInventoryAssetType.object:
                    Button("Wear / Attach") { }
                        .disabled(true)
                    Text("Wear / Attach needs a core inventory wear verb (F83-B5).")
                    Button("Unpack Box (Rez & Copy Contents)") { }
                        .disabled(true)
                    Text("Unpack Box needs the base rez + task-inventory surface (base follow-up C342-B1).")
                case MacInventoryAssetType.clothing, MacInventoryAssetType.bodyPart:
                    Button("Wear") { }
                        .disabled(true)
                    Text("Wear needs a core clothing wear verb (F83-B4).")
                case MacInventoryAssetType.gesture:
                    Button("Play Gesture") {
                        let result = adapter.playGesture(item: item)
                        if case .refused(let reason) = result { actionError = reason }
                    }
                    Button("Activate Gesture") { }
                        .disabled(true)
                    Text("Activate Gesture needs a core gesture-activate verb (F83-B6).")
                default:
                    EmptyView()
                }
            }
            if caps.canCreateSubfolder {
                Button("New Folder") {
                    newFolderName = ""
                    switch target {
                    case .folder(let f): createFolderParentId = f.id
                    case .item(let i): createFolderParentId = i.parentId
                    }
                }
                if case .folder(let f) = target, !caps.isTrashRootFolder {
                    Button("New Notecard Here") {
                        adapter.openNotecardEditor(mode: .create(folderId: f.id))
                    }
                }
            }
            if caps.canRename {
                Button("Rename") { beginRename(target) }
            }
            if caps.canMove {
                Button("Move to Folder…") {
                    moveSearchQuery = ""
                    movingTarget = target
                }
            }
            if caps.canMoveToTrash {
                Button("Move to Trash") { moveToTrash(target) }
            }
            if caps.canDeletePermanentlyWithConfirm {
                Button("Delete Permanently…", role: .destructive) {
                    confirmPermanentDelete = target
                }
            }
            if caps.canEmptyTrashWithConfirm {
                Button("Empty Trash…", role: .destructive) { }
                    .disabled(true)
                Text("Empty Trash needs the core purge verb (F83-B2).")
            }
            if caps.isProtectedSystemFolder && !caps.isTrashRootFolder {
                Text("Protected system folders cannot be renamed, moved, or deleted.")
            }
        }
    }

    private func beginRename(_ target: MacInventoryTarget) {
        renameText = target.name
        renamingTarget = target
    }

    private func moveToTrash(_ target: MacInventoryTarget) {
        Task {
            let result = await adapter.moveToTrash(target: target)
            if case .refused(let reason) = result { actionError = reason }
        }
    }
}

/// A stable identity for the create-folder sheet's parent
/// (sheets keyed by an optional String cannot use `.sheet(item:)`
/// directly).
private struct MacInventoryParentRef: Identifiable {
    let id: String
}

/// The sidebar's recursive folder tree (disclosure groups,
/// name-sorted — the trunk's `children` order). Rows are plain
/// buttons (List selection needs tagged rows; the button keeps
/// the selected folder highlighted without that machinery).
private struct MacInventoryFolderTreeRow: View {
    let folder: MacInventoryFolder
    let state: MacInventoryState
    let selectedId: String?
    let onSelect: (String) -> Void

    var body: some View {
        let kids = state.children(folder.id)
        if kids.isEmpty {
            Button { onSelect(folder.id) } label: {
                Label(folder.name, systemImage: folder.typeDefault == macTrashTypeDefault ? "trash" : "folder")
            }
            .buttonStyle(.plain)
            .background(selectedId == folder.id ? Color.accentColor.opacity(0.15) : Color.clear)
        } else {
            DisclosureGroup {
                ForEach(kids) { child in
                    MacInventoryFolderTreeRow(folder: child, state: state, selectedId: selectedId, onSelect: onSelect)
                }
            } label: {
                Button { onSelect(folder.id) } label: {
                    Label(folder.name, systemImage: folder.typeDefault == macTrashTypeDefault ? "trash" : "folder")
                }
                .buttonStyle(.plain)
                .background(selectedId == folder.id ? Color.accentColor.opacity(0.15) : Color.clear)
            }
        }
    }
}

/// One folder row in the detail list (the trunk's `FolderRow`).
private struct MacInventoryFolderRow<Actions: View>: View {
    let folder: MacInventoryFolder
    let state: MacInventoryState
    let showLocation: Bool
    let onOpen: () -> Void
    let actions: () -> Actions

    var body: some View {
        HStack {
            Button(action: onOpen) {
                HStack {
                    Image(systemName: folder.typeDefault == macTrashTypeDefault ? "trash" : "folder")
                    VStack(alignment: .leading) {
                        Text(folder.name)
                        if showLocation, let parent = folder.parentId {
                            Text(state.folderBreadcrumb(parent))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Menu {
                actions()
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .buttonStyle(.plain)
            .help("Folder actions")
        }
    }
}

/// One item row in the detail list (the trunk's `ItemRow`).
private struct MacInventoryItemRow<Actions: View>: View {
    let item: MacInventoryItem
    let state: MacInventoryState
    /// Starred from the action menu (the pc prefixes "★ " in
    /// its cell renderer; the star is the only favourite marker
    /// on the row).
    let isFavourite: Bool
    let showLocation: Bool
    let onPrimaryTap: () -> Void
    let actions: () -> Actions

    var body: some View {
        HStack {
            Button(action: onPrimaryTap) {
                HStack {
                    Image(systemName: item.assetType == MacInventoryAssetType.landmark ? "mappin" : item.assetType == MacInventoryAssetType.notecard ? "doc.text" : "doc")
                    VStack(alignment: .leading) {
                        Text((isFavourite ? "★ " : "") + item.name)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Menu {
                actions()
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .buttonStyle(.plain)
            .help("Item actions")
        }
    }

    private var subtitle: String {
        var parts = [macInventoryAssetTypeLabel(item.assetType)]
        if showLocation {
            parts.append(state.folderBreadcrumb(item.parentId))
        }
        if !item.description.isEmpty {
            parts.append(item.description)
        }
        return parts.joined(separator: " · ")
    }
}

/// The create-folder sheet (the trunk's New Folder dialog).
private struct MacInventoryCreateFolderSheet: View {
    let parentName: String
    @Binding var name: String
    let onCancel: () -> Void
    let onCreate: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Folder").font(.headline)
            Text("Inside: \(parentName)")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextField("Folder name", text: $name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !name.trimmingCharacters(in: .whitespaces).isEmpty { onCreate() } }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Create") { onCreate() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

/// The rename sheet (the trunk's Rename dialog, folder or item).
private struct MacInventoryRenameSheet: View {
    let target: MacInventoryTarget
    @Binding var text: String
    let onCancel: () -> Void
    let onSave: () -> Void

    private var title: String {
        switch target {
        case .folder: return "Rename Folder"
        case .item: return "Rename Item"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField("New name", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if !text.trimmingCharacters(in: .whitespaces).isEmpty { onSave() } }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") { onSave() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

/// The move-destination picker (the trunk's Move dialog:
/// searchable, breadcrumb per row, current parent marked and
/// not pickable, Trash and self-subtree excluded by the logic).
private struct MacInventoryMoveSheet: View {
    let target: MacInventoryTarget
    let state: MacInventoryState
    @Binding var query: String
    let onCancel: () -> Void
    let onPick: (MacInventoryFolder) -> Void

    private var destinations: [MacInventoryFolder] {
        let movingFolderId: String?
        if case .folder(let f) = target { movingFolderId = f.id } else { movingFolderId = nil }
        let q = query.trimmingCharacters(in: .whitespaces)
        return state.eligibleMoveTargets(movingFolderId: movingFolderId).filter { dest in
            q.isEmpty
                || dest.name.range(of: q, options: .caseInsensitive) != nil
                || state.folderBreadcrumb(dest.id).range(of: q, options: .caseInsensitive) != nil
        }
    }

    private var currentParentId: String? {
        switch target {
        case .folder(let f): return f.parentId
        case .item(let i): return i.parentId
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Move \"\(target.name)\"").font(.headline)
            TextField("Filter destination folders…", text: $query)
                .textFieldStyle(.roundedBorder)
            if destinations.isEmpty {
                Text("No matching destination folders.")
                    .foregroundStyle(.secondary)
            } else {
                List(destinations) { dest in
                    Button {
                        if dest.id != currentParentId { onPick(dest) }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(dest.name.isEmpty ? "My Inventory" : dest.name)
                            Text(dest.id == currentParentId
                                 ? "\(state.folderBreadcrumb(dest.id)) · Current folder"
                                 : state.folderBreadcrumb(dest.id))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(dest.id == currentParentId)
                }
                .frame(minHeight: 200)
            }
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { onCancel() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 480, height: 420)
    }
}

/// The notecard reader sheet (the trunk's Notecard UTF-8 Reader
/// modal): selectable body text, embedded SLurl teleport chips,
/// retry on error. The fetch itself is pending the core verb
/// (F83-B3) — until then the sheet shows the reason.
private struct MacInventoryNotecardReader: View {
    let item: MacInventoryItem
    let body: String?
    let isLoading: Bool
    let error: String?
    let onRetry: () -> Void
    let onClose: () -> Void
    let onEdit: () -> Void
    let onTeleportDestination: (MacSlurlDestination) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.name).font(.headline).lineLimit(2)
            if isLoading {
                ProgressView("Loading notecard…")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if let error = error {
                Text(error)
                    .foregroundStyle(.red)
                    .accessibilityLiveRegion(.polite)
                Button("Retry") { onRetry() }
            } else {
                let text = body ?? ""
                ScrollView {
                    Text(text.isEmpty ? "This notecard is empty." : text)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(minHeight: 140, maxHeight: 420)
                let slurls = macSlurls(in: text)
                if !slurls.isEmpty {
                    Divider()
                    Text("Embedded SLurl Destinations").font(.headline)
                    ForEach(slurls) { dest in
                        Button("TP: \(dest.toDisplayLabel())") {
                            onTeleportDestination(dest)
                        }
                        .help("Teleport to \(dest.toDisplayLabel()) — asks for confirmation first.")
                    }
                }
            }
            HStack {
                Button("Edit") { onEdit() }
                    .help("Edit this notecard (saving needs the base create/save surface, C342-B2).")
                Spacer()
                Button("Close") { onClose() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

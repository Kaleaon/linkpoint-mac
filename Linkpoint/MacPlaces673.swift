// MacPlaces673.swift — mirror cycle 673 (macOS leg).
//
// Origin: Android PR #1093 (merge 57444d6d, in the
// 57444d6d..d70978d5 range) — Places drawer landmark
// management: PlacesUiLogic (tabs, favorites-bar gate, pin
// detection, filter, name/description sanitize caps, default
// landmark name, save-here gate, link-target resolution,
// library read-only gate) over Favorites (folder typeDefault
// 23) and Landmarks (typeDefault 3).
//
// macOS translation, never an iOS/Android copy: the phone
// drawer becomes its own resizable auxiliary window
// (WindowGroup "places", opened from the Teleport menu,
// Cmd-Shift-P), mouse + keyboard first — click to select,
// double-click / Return to teleport, Delete key opens the
// trash confirmation sheet, right-click context menu for
// Teleport / Rename / Move to Trash, toolbar verbs mirror
// the context menu. No touch gestures, no drawer, no
// favorites bar strip (the bar-visibility policy is ported
// for the session chrome to consume; this window does not
// render a bar). Mutations go through the existing
// MacInventorySessionAdapter (rename / moveToTrash /
// teleportToLandmark); the base stays authoritative.
//
// Honest gaps: History and Destinations have no mac feed yet
// (no recent-teleport list, no grid destinations URL in the
// shell), so History shows a pending state and Destinations
// stays hidden via availableTabs(destinationsUrl: "").
// Create-landmark-here and pin/unpin need base verbs the mac
// adapter does not expose yet — policy ported, verbs absent.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

import SwiftUI

/// Places tabs (Android `PlacesTab`, same order).
public enum MacPlacesTab673: String, CaseIterable, Identifiable {
    case favorites
    case landmarks
    case history
    case destinations

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .favorites: return "Favorites"
        case .landmarks: return "Landmarks"
        case .history: return "History"
        case .destinations: return "Destinations"
        }
    }
}

/// Pure Places policy (Android `PlacesUiLogic`).
public enum MacPlaces673 {
    public static let maxLandmarkNameLength = 63
    public static let maxLandmarkDescriptionLength = 127
    /// Folder typeDefaults (Android PlacesDrawer doc comment).
    public static let favoritesFolderTypeDefault = 23
    public static let landmarksFolderTypeDefault = 3
    /// Landmark asset type (AT_LANDMARK).
    public static let landmarkAssetType = 3

    /// Destinations only appears with a non-blank grid URL.
    public static func availableTabs(destinationsUrl: String) -> [MacPlacesTab673] {
        destinationsUrl.trimmingCharacters(in: .whitespaces).isEmpty
            ? [.favorites, .landmarks, .history]
            : [.favorites, .landmarks, .history, .destinations]
    }

    /// A selected Destinations tab falls back to Favorites
    /// when the grid stops offering a destinations URL.
    public static func resolveSelectedTab(
        _ current: MacPlacesTab673, destinationsUrl: String
    ) -> MacPlacesTab673 {
        current == .destinations
            && destinationsUrl.trimmingCharacters(in: .whitespaces).isEmpty
            ? .favorites : current
    }

    public static func canExecuteLocationTeleport(
        isConnected: Bool, rlvaEnabled: Bool, canTeleportLocation: Bool
    ) -> Bool {
        isConnected && (!rlvaEnabled || canTeleportLocation)
    }

    /// Favorites-bar visibility for the session chrome
    /// (ported policy; the bar itself is not rendered by
    /// this window).
    public static func shouldShowFavoritesBar(
        isZen: Bool, showFavoritesBarPref: Bool,
        rlvaEnabled: Bool, canTeleportLandmark: Bool
    ) -> Bool {
        !isZen && showFavoritesBarPref
            && (!rlvaEnabled || canTeleportLandmark)
    }

    /// Pinned = a favorite resolves to the same item, the
    /// same asset, or carries the same name + description
    /// (case-insensitive) — Android verbatim.
    public static func isLandmarkPinned(
        _ item: MacInventoryItem, favorites: [MacInventoryItem],
        state: MacInventoryState
    ) -> Bool {
        let targetAsset = state.resolveItem(item).assetId
        return favorites.contains { fav in
            let favAsset = state.resolveItem(fav).assetId
            return fav.id == item.id
                || (targetAsset != nil && favAsset == targetAsset)
                || (fav.name.lowercased() == item.name.lowercased()
                    && fav.description.lowercased()
                        == item.description.lowercased())
        }
    }

    public static func filterLandmarks(
        _ landmarks: [MacInventoryItem], query: String
    ) -> [MacInventoryItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return landmarks }
        return landmarks.filter {
            $0.name.range(of: q, options: .caseInsensitive) != nil
                || $0.description.range(of: q, options: .caseInsensitive) != nil
        }
    }

    public static func sanitizeLandmarkName(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespaces)
            .prefix(maxLandmarkNameLength))
    }

    public static func sanitizeLandmarkDescription(_ raw: String) -> String {
        String(raw.trimmingCharacters(in: .whitespaces)
            .prefix(maxLandmarkDescriptionLength))
    }

    public static func defaultLandmarkName(
        regionName: String, parcelName: String?,
        x: Int, y: Int, z: Int
    ) -> String {
        let cleanParcel = parcelName?
            .trimmingCharacters(in: .whitespaces)
        let base: String
        if let cleanParcel, !cleanParcel.isEmpty {
            base = "\(cleanParcel), \(regionName) (\(x), \(y), \(z))"
        } else {
            base = "\(regionName) (\(x), \(y), \(z))"
        }
        return String(base.prefix(maxLandmarkNameLength))
    }

    public static func canSaveLandmarkHere(
        isConnected: Bool, regionName: String?
    ) -> Bool {
        isConnected
            && !(regionName?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    }

    public static func hasTrashFolder(_ state: MacInventoryState) -> Bool {
        state.trashFolderId() != nil
    }

    /// Favorites links (assetType 24) edit/delete through
    /// their backing landmark entry.
    public static func resolveEditableLandmarkTarget(
        _ item: MacInventoryItem, state: MacInventoryState
    ) -> MacInventoryItem {
        state.resolveItem(item)
    }

    /// Library items are read-only (Android `canMutateLandmark`
    /// over `isLibraryItem`). The mac state has no library
    /// root id yet, so the seam is an ancestor folder named
    /// "Library"; the base remains authoritative if this
    /// gate is wrong (G-673-mac-1).
    public static func isLibraryItem(
        _ item: MacInventoryItem, state: MacInventoryState
    ) -> Bool {
        var cur: String? = item.parentId
        var visited = Set<String>()
        while let c = cur, visited.insert(c).inserted {
            guard let folder = state.folders[c] else { return false }
            if folder.name == "Library" { return true }
            cur = folder.parentId
        }
        return false
    }

    public static func canMutateLandmark(
        _ item: MacInventoryItem, state: MacInventoryState
    ) -> Bool {
        !isLibraryItem(item, state: state)
            && !isLibraryItem(state.resolveItem(item), state: state)
    }

    /// Landmark items under the folder carrying
    /// [typeDefault] (subtree included), name-sorted.
    public static func landmarks(
        in state: MacInventoryState, folderTypeDefault: Int
    ) -> [MacInventoryItem] {
        guard let root = state.folders.values.first(
            where: { $0.typeDefault == folderTypeDefault }) else {
            return []
        }
        var out: [MacInventoryItem] = []
        for (parentId, items) in state.items
        where state.isInSubtree(parentId, root.id) {
            out.append(contentsOf: items.filter {
                state.effectiveAssetType($0) == landmarkAssetType
            })
        }
        return out.sorted {
            $0.name.lowercased() < $1.name.lowercased()
        }
    }

    public static func favorites(
        in state: MacInventoryState
    ) -> [MacInventoryItem] {
        landmarks(in: state, folderTypeDefault: favoritesFolderTypeDefault)
    }

    public static func allLandmarks(
        in state: MacInventoryState
    ) -> [MacInventoryItem] {
        landmarks(in: state, folderTypeDefault: landmarksFolderTypeDefault)
    }
}

/// The Places auxiliary window. Reads the shared inventory
/// adapter (same instance as the Inventory window, so both
/// windows stay consistent); verbs route through it.
public struct MacPlaces673View: View {
    @ObservedObject public var adapter: MacInventorySessionAdapter
    @State private var tab: MacPlacesTab673 = .favorites
    @State private var query: String = ""
    @State private var selection: String?
    @State private var renameTarget: MacInventoryItem?
    @State private var renameText: String = ""
    @State private var trashTarget: MacInventoryItem?
    @State private var statusLine: String = ""

    public init(adapter: MacInventorySessionAdapter) {
        self.adapter = adapter
    }

    private var rows: [MacInventoryItem] {
        let source: [MacInventoryItem]
        switch tab {
        case .favorites:
            source = MacPlaces673.favorites(in: adapter.state)
        case .landmarks:
            source = MacPlaces673.allLandmarks(in: adapter.state)
        case .history, .destinations:
            source = []
        }
        return MacPlaces673.filterLandmarks(source, query: query)
    }

    private var selectedItem: MacInventoryItem? {
        rows.first { $0.id == selection }
    }

    public var body: some View {
        VStack(spacing: 0) {
            Picker("Places", selection: $tab) {
                ForEach(MacPlaces673.availableTabs(destinationsUrl: "")) {
                    Text($0.title).tag($0)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding([.horizontal, .top], 12)

            if tab == .history {
                Text("Teleport history is not wired on macOS yet.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if !adapter.isSessionAttached {
                Text("No session — places are unavailable until login.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(rows, selection: $selection) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                        if !item.description.isEmpty {
                            Text(item.description)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .contextMenu {
                        Button("Teleport") { teleport(item) }
                        Button("Rename…") { beginRename(item) }
                            .disabled(!MacPlaces673.canMutateLandmark(
                                item, state: adapter.state))
                        Divider()
                        Button("Move to Trash…", role: .destructive) {
                            trashTarget = item
                        }
                        .disabled(!MacPlaces673.canMutateLandmark(
                            item, state: adapter.state)
                            || !MacPlaces673.hasTrashFolder(adapter.state))
                    }
                }
                .onSubmit { if let item = selectedItem { teleport(item) } }
                .onDeleteCommand {
                    if let item = selectedItem,
                       MacPlaces673.canMutateLandmark(
                           item, state: adapter.state) {
                        trashTarget = item
                    }
                }
                .overlay {
                    if rows.isEmpty {
                        Text(query.isEmpty
                             ? "Nothing here yet."
                             : "No places match the filter.")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if !statusLine.isEmpty {
                Text(statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            }
        }
        .searchable(text: $query, prompt: "Filter places")
        .navigationTitle("Places")
        .toolbar {
            ToolbarItemGroup {
                Button("Teleport") {
                    if let item = selectedItem { teleport(item) }
                }
                .disabled(selectedItem == nil)
                Button("Rename…") {
                    if let item = selectedItem { beginRename(item) }
                }
                .disabled(selectedItem.map {
                    !MacPlaces673.canMutateLandmark(
                        $0, state: adapter.state)
                } ?? true)
            }
        }
        .sheet(item: $renameTarget) { item in
            VStack(alignment: .leading, spacing: 12) {
                Text("Rename Landmark").font(.headline)
                TextField("Name", text: $renameText)
                    .frame(minWidth: 320)
                    .onSubmit { commitRename(item) }
                HStack {
                    Spacer()
                    Button("Cancel") { renameTarget = nil }
                        .keyboardShortcut(.cancelAction)
                    Button("Rename") { commitRename(item) }
                        .keyboardShortcut(.defaultAction)
                        .disabled(MacPlaces673
                            .sanitizeLandmarkName(renameText).isEmpty)
                }
            }
            .padding(20)
        }
        .confirmationDialog(
            "Move this landmark to Trash?",
            isPresented: Binding(
                get: { trashTarget != nil },
                set: { if !$0 { trashTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                if let item = trashTarget { commitTrash(item) }
            }
            Button("Cancel", role: .cancel) { trashTarget = nil }
        } message: {
            Text(trashTarget?.name ?? "")
        }
    }

    private func teleport(_ item: MacInventoryItem) {
        let target = MacPlaces673.resolveEditableLandmarkTarget(
            item, state: adapter.state)
        _ = adapter.teleportToLandmark(item: target)
        statusLine = "Teleporting to \(target.name)…"
    }

    private func beginRename(_ item: MacInventoryItem) {
        renameText = item.name
        renameTarget = MacPlaces673.resolveEditableLandmarkTarget(
            item, state: adapter.state)
    }

    private func commitRename(_ item: MacInventoryItem) {
        let clean = MacPlaces673.sanitizeLandmarkName(renameText)
        renameTarget = nil
        Task {
            let result = await adapter.rename(
                target: .item(item), newName: clean)
            statusLine = "\(result)"
        }
    }

    private func commitTrash(_ item: MacInventoryItem) {
        let target = MacPlaces673.resolveEditableLandmarkTarget(
            item, state: adapter.state)
        trashTarget = nil
        Task {
            let result = await adapter.moveToTrash(target: .item(target))
            statusLine = "\(result)"
        }
    }
}

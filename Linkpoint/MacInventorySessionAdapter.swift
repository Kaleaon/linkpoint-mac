import CoreGraphics
import Foundation
import Observation
import SwiftUI

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides the inventory view) that
// touches the generated framework for AISv3 inventory mutations
// and item actions. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md — it has NOT been
// compiled against a built framework (no Xcode on this VM; base
// Apple targets UNVERIFIED), and no live `ViewerSession` exists
// in the shell yet, so no live session exists to construct this
// adapter with. The adapter takes the session as an attach
// parameter on purpose: it cannot be used before a session
// exists, and it never opens a UDP circuit or a login on its own.
//
// Line pins below are against the LOCAL base-seed read (HEAD
// 9ab9dd4, "Record automated bug/log reporting core diagnostics
// as CORE LANDED") — the remote base main is f251ca87 at cycle
// start and U-67 is in flight there, so re-pin against the
// framework header on the first Xcode build. On that build, open
// the generated header (LinkpointBase.framework/Headers/
// LinkpointBase-Swift.h — the module name itself is the first
// thing to confirm: Kotlin/Native derives it from the base
// project name `linkpoint-base`, so it may arrive as
// `LinkpointBase` or `linkpoint_base`) and correct, in this file
// only:
//   * the `import` below and every `LinkpointBase.`
//     qualification;
//   * `ViewerSession.inventory.value` — a public `val` of type
//     `StateFlow<InventoryState>` (base ViewerSession.kt:147);
//     the `.value` read is the ScriptDialog adapter precedent
//     (`session.offers.value`); confirm the Kotlin Map surfaces
//     as NSDictionary with `Uuid` keys and the Kotlin List as
//     NSArray, and that `InventoryFolder.id` / `.parentId` /
//     `.name` / `.typeDefault` / `.version` and
//     `InventoryItem.id` / `.parentId` / `.name` /
//     `.assetType` / `.invType` / `.description` / `.assetId`
//     surface with those names (base model/InventoryFolder.kt,
//     model/Models.kt:114-145);
//   * `ViewerSession.fetchInventoryFolder(folderId:)`
//     (base ViewerSession.kt:3981, `suspend fun`) —
//     Kotlin suspend exports as Swift `async`;
//   * `ViewerSession.createInventoryFolder(parentId:name:
//     typeDefault:)` (base ViewerSession.kt:4362, `suspend
//     fun`, Kotlin default `typeDefault = -1` exports with all
//     parameters in Swift; pass -1 explicitly);
//   * `ViewerSession.deleteInventoryItem(itemId:)` (:4382) and
//     `deleteInventoryFolder(folderId:)` (:4408), both `suspend`;
//   * `ViewerSession.renameInventoryItem(itemId:newName:)`
//     (:4434) and `renameInventoryFolder(folderId:newName:)`
//     (:4449), both `suspend`;
//   * `ViewerSession.updateInventoryItem(itemId:name:
//     description:)` (:4469) and `updateInventoryFolder(folderId:
//     name:typeDefault:)` (:4492), both `suspend` with nullable
//     defaults — pass nil for the fields to leave alone;
//   * `ViewerSession.moveInventoryItem(itemId:targetFolderId:
//     newName:)` (:4518) and `moveInventoryFolder(folderId:
//     targetParentId:)` (:4531) — NOT suspend in Kotlin, so they
//     export as synchronous Swift funcs; the adapter still calls
//     them from a Task so the UI never blocks;
//   * `ViewerSession.createInventoryLink(destFolderId:targetId:
//     isFolderTarget:targetInvType:name:description:)` (:4550,
//     `suspend fun`, returns `Uuid?`);
//   * `ViewerSession.teleportToLandmark(landmarkId:)` (base
//     ViewerSession.kt:2780) — takes the landmark's INVENTORY
//     ITEM id, not its asset id (D83-2: the trunk calls
//     `teleportToLandmark(assetId, name)`; the base sends
//     TeleportLandmarkRequest Low 65 with the item id);
//   * `ViewerSession.playGesture(itemId:)` (base
//     ViewerSession.kt:2828, returns Bool);
//   * `LinkpointBase.Uuid.parse(text:)` — the failable parse
//     (base Uuid.kt:80, returns `Uuid?`); prefer it over the
//     throwing `fromString` (Uuid.kt:76). The AreaSearch
//     precedent calls `Uuid.fromString` with `if let` — that
//     spelling is uncompiled (no Xcode here) and may need the
//     same `parse` correction on the first build; do not copy it.
// Do NOT work around a mismatch by re-implementing the inventory
// wire behaviour in Swift: shared behaviour travels via
// linkpoint-base, always.
//
// BASE GAPS (recorded in docs/INVENTORY-MUTATIONS-ACTIONS-MACOS.md,
// NOT worked around here):
//   * F83-B1 — base `InventoryState` carries no Trash /
//     protected / subtree / breadcrumb / search /
//     eligible-target helpers; the shell computes them in
//     MacInventory.swift from the state snapshot.
//   * F83-B2 — base has no purge verb (no
//     `purgeInventoryFolder`, no `PurgeInventoryDescendents`
//     sender in the session); Empty Trash is disabled in the
//     view until it lands.
//   * F83-B3 — base has no `fetchNotecardText` and no
//     NotecardParser; the reader UI + parser are built, the
//     fetch returns `.unavailable` until it lands.
//   * F83-B4 — base has no wear verb for clothing / body parts
//     (no `attachInventoryItem` / `wearInventoryItem`); the Wear
//     row is disabled until it lands.
//   * F83-B5 — base has no wear/attach verb for objects
//     (`rezAttachment` needs the agent id as owner, and
//     `ViewerSession.agentId` is private, :708); the Wear /
//     Attach row is disabled until a base verb or a public
//     agent id lands.
//   * F83-B6 — base has no gesture-activate verb (only
//     `playGesture`); Activate Gesture is disabled until it
//     lands.
//   * C342-B1 (cycle 342) — base has no Quick Unpacker engine:
//     no rez-to-ground verb, no task-inventory fetch, and no
//     `MoveTaskInventory` sender (`copyTaskInventoryToFolder`
//     is new in the trunk's `a60b1d1c` core half, not in
//     linkpoint-base). The banner + state land in the shell;
//     "Unpack Box" is disabled in the menu until it lands.
//   * C342-B2 (cycle 342) — base has no notecard create/save
//     verbs (`createNotecardAsync` / `saveNotecardText`, both
//     new in the trunk's `a60b1d1c` core half, using the
//     `UpdateNotecardAgentInventory` capability). The editor
//     dialog + model land in the shell; Save stays disabled
//     until they land.

/// The ways a folder creation can fail the shell's strict
/// id check (PR #22: the service must return a real new id —
/// trunk ViewerSession.kt `require(newId != parentId)` and
/// AisClient.kt's blank/parent check, e70ddb41). The base
/// AisClient already throws when no id comes back; the shell
/// checks the id it was handed before accepting it.
public enum MacInventoryCreateFolderError: Error, LocalizedError {
    case noFolderIdReturned
    case returnedParentId

    public var errorDescription: String? {
        switch self {
        case .noFolderIdReturned:
            return "The inventory service returned no folder ID."
        case .returnedParentId:
            return "The inventory service returned the parent as the new folder ID."
        }
    }
}

/// The outcome of an inventory verb: sent to the base, refused
/// with the reason, no session attached, or unavailable because
/// the base verb does not exist yet (the group-chat
/// `MacGroupChatActionResult` pattern, extended with the
/// unavailable case so the view can show the base follow-up).
public enum MacInventoryActionResult: Equatable {
    case sent
    case refused(String)
    case noSession
    case unavailable(String)
}

/// The inventory half of the base session, behind a class the
/// Inventory window and the session screen read: the fetched
/// folder tree, the current folder, the search state, and the
/// verbs that mutate it. Polls the core once a second while
/// attached (the filter-log precedent); each fire is one
/// synchronous `.value` snapshot.
@Observable
public final class MacInventorySessionAdapter {
    /// The fetched inventory snapshot, as the shell models it.
    public private(set) var state: MacInventoryState = MacInventoryState()
    /// The folder the detail list shows (a path below root).
    public private(set) var path: [String] = []
    /// The search text; a non-blank query searches all loaded
    /// folders and items instead of the current folder.
    public var searchQuery: String = ""
    /// The selected folder's id, or nil when the root is shown.
    public private(set) var selectedFolderId: String?
    /// One-line status for the window subtitle.
    public private(set) var statusLine: String = "No session — inventory is unavailable until login."
    /// Whether a live session is attached.
    public private(set) var isSessionAttached: Bool = false
    /// True while a mutation is in flight (the trunk's
    /// `mutationBusy` spinner).
    public private(set) var mutationBusy: Bool = false
    /// The last mutation error, shown as the window's error line.
    public private(set) var lastError: String?
    /// The last folder-load failure, sticky until a fetch
    /// succeeds or the user retries (PR #22 retry UI: the 1 s
    /// poll clears `lastError` on every snapshot, so a load
    /// failure needs its own line or the Retry button would
    /// flash away within a second).
    public private(set) var loadError: String?
    /// The folder whose load failed (the retry target).
    public private(set) var failedFolderId: String?
    /// The notecard the reader shows, if one is open.
    public private(set) var readingNotecard: MacInventoryItem?
    /// The reader's body text, once fetched.
    public private(set) var notecardBody: String?
    /// True while the reader waits on the fetch.
    public private(set) var notecardLoading: Bool = false
    /// The reader's error, when the fetch failed or is unavailable.
    public private(set) var notecardError: String?
    /// The Quick Unpacker progress state the banner shows
    /// (cycle 342, trunk `UnpackProgressState`); idle until
    /// the engine lands (C342-B1).
    public private(set) var unpackProgress: MacUnpackProgressState = .idle
    /// The texture the preview sheet shows, if one is open.
    public private(set) var previewingTexture: MacInventoryItem?
    /// The preview's decoded image, once fetched.
    public private(set) var texturePreviewImage: CGImage?
    /// The preview image's dimensions + alpha flag.
    public private(set) var texturePreviewWidth: Int = 0
    public private(set) var texturePreviewHeight: Int = 0
    public private(set) var texturePreviewHasAlpha: Bool = false
    /// True while the preview waits on the fetch.
    public private(set) var texturePreviewLoading: Bool = false
    /// The preview's error, when the fetch failed or is unavailable.
    public private(set) var texturePreviewError: String?
    /// The notecard editor's mode, when the editor is open.
    public private(set) var notecardEditorMode: MacNotecardEditMode?

    @ObservationIgnored private var session: LinkpointBase.ViewerSession?
    @ObservationIgnored private var pollTimer: Timer?

    // MARK: Session cycle

    /// Attach the live session. The session cycle calls this
    /// once a `ViewerSession` exists; until then the adapter
    /// holds no inventory and the window shows the no-session
    /// state. Attaching starts the 1 s poll and fetches the
    /// root folder's contents once.
    public func attach(session: LinkpointBase.ViewerSession) {
        self.session = session
        isSessionAttached = true
        statusLine = "Inventory — fetching the root folder…"
        startPolling()
        refreshFromCore()
    }

    /// Detach the session (logout path): stop polling and drop
    /// the snapshot. Never called while a mutation is in flight
    /// — the caller waits for `mutationBusy` to clear first.
    public func detach() {
        stopPolling()
        session = nil
        isSessionAttached = false
        state = MacInventoryState()
        path = []
        searchQuery = ""
        selectedFolderId = nil
        readingNotecard = nil
        notecardBody = nil
        notecardLoading = false
        notecardError = nil
        lastError = nil
        loadError = nil
        failedFolderId = nil
        statusLine = "No session — inventory is unavailable until login."
    }

    /// Reset on disconnect (the Log Out button's call): detach
    /// and clear the snapshot.
    public func resetOnDisconnected() {
        detach()
    }

    // MARK: Polling

    /// Poll the core once a second while attached (the
    /// filter-log precedent). The timer fires on the main run
    /// loop; each fire is one synchronous snapshot.
    public func startPolling() {
        guard pollTimer == nil, session != nil else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.refreshFromCore()
        }
    }

    public func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    /// One synchronous snapshot of `session.inventory.value`,
    /// mapped onto the shell models. Never throws — a mapping
    /// miss leaves the previous snapshot in place and records
    /// the reason in the status line. Records the mapping
    /// skipped as malformed are counted, not silently dropped
    /// (PR #22's fail-loudly rule at the shell's mapping layer:
    /// the poll cannot throw, so the count rides the status
    /// line instead).
    public func refreshFromCore() {
        guard let session = session else { return }
        guard let baseState = session.inventory.value as? LinkpointBase.InventoryState else {
            statusLine = "Inventory — the core state did not map (first-Xcode-build pin)."
            return
        }
        let mapped = macInventoryState(from: baseState)
        // Cycle 631: 1 s poll — equal snapshot/status
        // must not invalidate the inventory window.
        if state != mapped.state { state = mapped.state }
        if let root = state.rootId {
            var nextStatus = "Inventory — \(state.folders.count) folders known."
            if mapped.skippedFolders + mapped.skippedItems > 0 {
                nextStatus += " (\(mapped.skippedFolders + mapped.skippedItems) malformed record(s) skipped.)"
            }
            if statusLine != nextStatus { statusLine = nextStatus }
            if selectedFolderId == nil { selectedFolderId = root }
        } else {
            let nextStatus = "Inventory — the grid sent no inventory skeleton yet."
            if statusLine != nextStatus { statusLine = nextStatus }
        }
        if lastError != nil { lastError = nil }
    }

    // MARK: Navigation

    /// Open a folder: set the path and fetch its contents the
    /// first time it is opened (the trunk's `LaunchedEffect`
    /// fetch-on-open).
    public func openFolder(_ folderId: String) {
        guard state.folders[folderId] != nil else { return }
        if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty == false {
            // A search hit opens its folder and clears the search
            // (the trunk's `navigationPathTo` + `filterQuery = ""`).
            path = state.navigationPathTo(folderId)
            searchQuery = ""
        } else {
            path.append(folderId)
        }
        selectedFolderId = folderId
        fetchFolderIfNeeded(folderId)
    }

    /// Go up one folder (the trunk's BackHandler / Up button).
    public func goUp() {
        guard !path.isEmpty else { return }
        path.removeLast()
        selectedFolderId = path.last ?? state.rootId
    }

    /// Fetch a folder's contents the first time it is opened.
    /// A failure is sticky (`loadError` / `failedFolderId`) so
    /// the view can offer a Retry — PR #22's fail-loudly rule:
    /// an id that does not parse and a fetch that throws are
    /// load failures, never quiet no-ops.
    public func fetchFolderIfNeeded(_ folderId: String) {
        fetchFolder(folderId, forceRefresh: false)
    }

    /// Forced folder refresh (Android 117B `inventory_refresh`
    /// / `forceRefreshNonce`, cycle 463): bypasses the loaded
    /// guard so Refresh re-fetches an already-loaded folder.
    public func forceRefreshFolder(_ folderId: String) {
        fetchFolder(folderId, forceRefresh: true)
    }

    private func fetchFolder(_ folderId: String, forceRefresh: Bool) {
        guard let session = session else { return }
        guard MacContentsCopyPolicy.shouldFetchFolder(
            forcedRefresh: forceRefresh,
            alreadyLoaded: state.loaded.contains(folderId)) else { return }
        guard let uuid = LinkpointBase.Uuid.parse(text: folderId) else {
            lastError = "The folder id did not parse as a UUID."
            loadError = lastError
            failedFolderId = folderId
            return
        }
        Task {
            do {
                try await session.fetchInventoryFolder(folderId: uuid)
                await MainActor.run {
                    if self.failedFolderId == folderId {
                        self.loadError = nil
                        self.failedFolderId = nil
                    }
                    self.refreshFromCore()
                }
            } catch {
                await MainActor.run {
                    self.lastError = error.localizedDescription
                    self.loadError = error.localizedDescription
                    self.failedFolderId = folderId
                }
            }
        }
    }

    /// Retry the failed folder load (the inventory error line's
    /// Retry button — trunk InfoScreens.kt `inventoryLoadAttempt`
    /// re-triggers the fetch effect). A failed folder is never
    /// in `loaded`, so the fetch guard passes; clearing the
    /// sticky error first keeps a second failure from looking
    /// stale. Falls back to the selected folder when no load has
    /// failed yet; does nothing with no folder selected.
    public func retryFolderLoad() {
        guard let folderId = failedFolderId ?? selectedFolderId else { return }
        loadError = nil
        lastError = nil
        fetchFolderIfNeeded(folderId)
    }

    // MARK: Mutations (all go through the base session verbs)

    /// Runs a mutation with the busy flag + error line (the
    /// trunk's `runMutation` wrapper).
    private func runMutation(_ actionLabel: String, _ block: @escaping () async throws -> Void) async -> MacInventoryActionResult {
        guard session != nil else { return .noSession }
        await MainActor.run {
            self.mutationBusy = true
            self.lastError = nil
        }
        do {
            try await block()
            await MainActor.run {
                self.mutationBusy = false
                self.refreshFromCore()
            }
            return .sent
        } catch {
            let message = error.localizedDescription
            await MainActor.run {
                self.mutationBusy = false
                self.lastError = message
            }
            return .refused(message)
        }
    }

    /// Create a folder under [parentId] (base
    /// `createInventoryFolder`, :4362 — AIS3 first, UDP
    /// otherwise, server-assigned id over AIS3). The returned id
    /// must be a real new id, never the parent (PR #22) — the
    /// check runs inside the mutation so a bad answer lands on
    /// the error line, not in local state.
    public func createFolder(parentId: String, name: String) async -> MacInventoryActionResult {
        guard let uuid = LinkpointBase.Uuid.parse(text: parentId) else { return .refused("The parent folder id did not parse.") }
        let clean = name.trimmingCharacters(in: .whitespaces).isEmpty ? macInventoryBlankFolderName : String(name.trimmingCharacters(in: .whitespaces).prefix(macInventoryNameMaxLength))
        return await runMutation("create folder") {
            guard let created = try await self.session?.createInventoryFolder(parentId: uuid, name: clean, typeDefault: -1) else {
                throw MacInventoryCreateFolderError.noFolderIdReturned
            }
            guard created.description.lowercased() != parentId.lowercased() else {
                throw MacInventoryCreateFolderError.returnedParentId
            }
        }
    }

    /// Rename a folder or an item (base `renameInventoryFolder`
    /// :4449 / `renameInventoryItem` :4434 — AIS3 PATCH, or the
    /// full-record UDP update on fallback).
    public func rename(target: MacInventoryTarget, newName: String) async -> MacInventoryActionResult {
        let clean = newName.trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { return .refused("The new name cannot be blank.") }
        let trimmed = String(clean.prefix(macInventoryNameMaxLength))
        guard let uuid = LinkpointBase.Uuid.parse(text: target.id) else { return .refused("The id did not parse.") }
        switch target {
        case .folder:
            return await runMutation("rename") {
                try await self.session?.renameInventoryFolder(folderId: uuid, newName: trimmed)
            }
        case .item:
            return await runMutation("rename") {
                try await self.session?.renameInventoryItem(itemId: uuid, newName: trimmed)
            }
        }
    }

    /// Move a folder or an item (base `moveInventoryFolder`
    /// :4531 / `moveInventoryItem` :4518 — always UDP, rule 4;
    /// the trunk's AIS MOVE is a trunk-only verb, F83-B1).
    public func move(target: MacInventoryTarget, to destinationId: String) async -> MacInventoryActionResult {
        guard let uuid = LinkpointBase.Uuid.parse(text: target.id),
              let dest = LinkpointBase.Uuid.parse(text: destinationId) else {
            return .refused("The folder id did not parse.")
        }
        switch target {
        case .folder:
            return await runMutation("move") {
                self.session?.moveInventoryFolder(folderId: uuid, targetParentId: dest)
            }
        case .item:
            return await runMutation("move") {
                self.session?.moveInventoryItem(itemId: uuid, targetFolderId: dest, newName: "")
            }
        }
    }

    /// Move a folder or an item to Trash (the trunk's
    /// `trashInventoryFolderAsync` / `trashInventoryItemAsync`
    /// are move-to-Trash; the base has no trash verb, so the
    /// adapter moves to the Trash folder id directly).
    public func moveToTrash(target: MacInventoryTarget) async -> MacInventoryActionResult {
        guard let trashId = state.trashFolderId() else {
            return .refused("This grid has no Trash folder.")
        }
        return await move(target: target, to: trashId)
    }

    /// Permanently delete a folder or an item (base
    /// `deleteInventoryFolder` :4408 / `deleteInventoryItem`
    /// :4382 — AIS3 first, UDP otherwise; a 410 is reconciled
    /// by the base, not an error).
    public func deletePermanently(target: MacInventoryTarget) async -> MacInventoryActionResult {
        guard let uuid = LinkpointBase.Uuid.parse(text: target.id) else { return .refused("The id did not parse.") }
        switch target {
        case .folder:
            return await runMutation("delete") {
                try await self.session?.deleteInventoryFolder(folderId: uuid)
            }
        case .item:
            return await runMutation("delete") {
                try await self.session?.deleteInventoryItem(itemId: uuid)
            }
        }
    }

    /// Empty a folder (the trunk's `purgeInventoryFolderAsync`).
    /// UNAVAILABLE: the base has no purge verb (F83-B2) — no
    /// `purgeInventoryFolder`, no `PurgeInventoryDescendents`
    /// sender in the session. The view disables Empty Trash
    /// until it lands; this method exists so the call site is
    /// already written.
    public func purgeFolder(_ folderId: String) async -> MacInventoryActionResult {
        .unavailable("Empty Trash needs the core purge verb (base follow-up F83-B2).")
    }

    // MARK: Item actions

    /// Teleport to a landmark (base `teleportToLandmark`
    /// :2780 — the landmark's INVENTORY ITEM id, D83-2).
    public func teleportToLandmark(item: MacInventoryItem) -> MacInventoryActionResult {
        guard let session = session else { return .noSession }
        guard let uuid = LinkpointBase.Uuid.parse(text: item.id) else { return .refused("The landmark id did not parse.") }
        session.teleportToLandmark(landmarkId: uuid)
        return .sent
    }

    /// Play a gesture (base `playGesture` :2828).
    public func playGesture(item: MacInventoryItem) -> MacInventoryActionResult {
        guard let session = session else { return .noSession }
        guard let uuid = LinkpointBase.Uuid.parse(text: item.id) else { return .refused("The gesture id did not parse.") }
        return session.playGesture(itemId: uuid) ? .sent : .refused("The gesture could not be played.")
    }

    /// Wear / attach an object from inventory. UNAVAILABLE: the
    /// base has no inventory wear/attach verb, and
    /// `rezAttachment` needs the agent id as owner while
    /// `ViewerSession.agentId` is private (:708) — F83-B5.
    public func wearOrAttach(item: MacInventoryItem) -> MacInventoryActionResult {
        .unavailable("Wear / Attach needs a core inventory wear verb (base follow-up F83-B5).")
    }

    /// Wear a clothing or body-part item. UNAVAILABLE: the base
    /// has no wear verb for clothing / body parts — F83-B4.
    public func wear(item: MacInventoryItem) -> MacInventoryActionResult {
        .unavailable("Wear needs a core clothing wear verb (base follow-up F83-B4).")
    }

    /// Activate a gesture. UNAVAILABLE: the base exposes only
    /// `playGesture`, no gesture-activate verb — F83-B6.
    public func activateGesture(item: MacInventoryItem) -> MacInventoryActionResult {
        .unavailable("Activate Gesture needs a core gesture-activate verb (base follow-up F83-B6).")
    }

    // MARK: Notecard reader

    /// Open the notecard reader for [item]. The reader UI +
    /// parser are built (`MacNotecardParser`); the fetch itself
    /// is UNAVAILABLE until the base lands `fetchNotecardText`
    /// (F83-B3) — the reader shows that reason with a Retry
    /// button, and the call site is already written.
    public func openNotecard(item: MacInventoryItem) {
        readingNotecard = item
        notecardBody = nil
        notecardLoading = true
        notecardError = nil
        notecardLoading = false
        notecardError = "Reading this notecard needs the core ViewerAsset fetch (base follow-up F83-B3)."
    }

    /// Retry the notecard fetch (the reader's Retry button).
    public func retryNotecard() {
        guard let item = readingNotecard else { return }
        openNotecard(item: item)
    }

    /// Close the notecard reader.
    public func closeNotecard() {
        readingNotecard = nil
        notecardBody = nil
        notecardLoading = false
        notecardError = nil
    }

    // MARK: Shopping tools (cycle 342)

    /// Dismiss the unpack banner (trunk
    /// `dismissUnpackProgress`): back to Idle.
    public func dismissUnpackProgress() {
        unpackProgress = .idle
    }

    /// Manually delete a temporary rezzed box kept in-world
    /// after an unconfirmed unpack (Android 117B
    /// `deleteUnpackedBox`, cycle 463): the delete is sent
    /// only while connected and the banner always returns to
    /// Idle. Base exposes no deleteObject shell verb yet
    /// (G-463-2), so the send itself is still owed — the plan
    /// is returned so the gap is visible, never faked.
    @discardableResult
    public func deleteUnpackedBox(localId: UInt32)
        -> (sendDelete: Bool, resetToIdle: Bool) {
        let plan = MacSafeUnpackPolicy.deleteBoxPlan(
            connected: isSessionAttached)
        _ = localId
        if plan.resetToIdle { unpackProgress = .idle }
        return plan
    }

    /// Open the zoomable texture preview for [item]. The
    /// preview UI + RGBA8 conversion are built; the fetch
    /// itself is UNAVAILABLE until the macOS texture fetcher
    /// lands (O185-2 — no GetTexture capability client, no
    /// J2K decoder) — the sheet shows that reason with a
    /// Retry button, and the call site is already written.
    /// The fetch runs through the adapter (not the view) so
    /// the fetcher seam plugs in here.
    public func requestTexturePreview(item: MacInventoryItem) {
        previewingTexture = item
        texturePreviewImage = nil
        texturePreviewWidth = 0
        texturePreviewHeight = 0
        texturePreviewHasAlpha = false
        texturePreviewLoading = true
        texturePreviewError = nil
        texturePreviewLoading = false
        texturePreviewError = "Texture previews need the core texture fetcher (GetTexture + J2K decode, base follow-up O185-2)."
    }

    /// Retry the texture preview fetch (the sheet's Retry button).
    public func retryTexturePreview() {
        guard let item = previewingTexture else { return }
        requestTexturePreview(item: item)
    }

    /// Close the texture preview sheet.
    public func closeTexturePreview() {
        previewingTexture = nil
        texturePreviewImage = nil
        texturePreviewWidth = 0
        texturePreviewHeight = 0
        texturePreviewHasAlpha = false
        texturePreviewLoading = false
        texturePreviewError = nil
    }

    /// Open the notecard editor in [mode] (trunk
    /// `NotecardEditMode`). Save stays disabled in the
    /// dialog until the base lands `createNotecardAsync` /
    /// `saveNotecardText` (C342-B2); the dialog reports
    /// that reason itself.
    public func openNotecardEditor(mode: MacNotecardEditMode) {
        notecardEditorMode = mode
    }

    /// Close the notecard editor (typed text is discarded —
    /// the dialog only closes via Cancel / Escape).
    public func closeNotecardEditor() {
        notecardEditorMode = nil
    }

    // MARK: Base → shell mapping

    /// Maps a base `InventoryState` onto the shell models, plus
    /// the count of records skipped as malformed. The Kotlin
    /// `Map<Uuid, InventoryFolder>` surfaces as NSDictionary
    /// and `Map<Uuid, List<InventoryItem>>` as NSDictionary of
    /// NSArray — the casts below are the first-Xcode-build pins
    /// (see the banner). A record whose key or value does not
    /// cast is malformed and counted, never silently dropped.
    private func macInventoryState(from base: LinkpointBase.InventoryState) -> (state: MacInventoryState, skippedFolders: Int, skippedItems: Int) {
        var folders: [String: MacInventoryFolder] = [:]
        var skippedFolders = 0
        if let baseFolders = base.folders as? NSDictionary {
            for (key, value) in baseFolders {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let folder = value as? LinkpointBase.InventoryFolder else { skippedFolders += 1; continue }
                folders[uuid.description] = MacInventoryFolder(
                    id: uuid.description,
                    parentId: (folder.parentId as? LinkpointBase.Uuid)?.description,
                    name: folder.name,
                    typeDefault: Int(folder.typeDefault),
                    version: Int(folder.version))
            }
        }
        var items: [String: [MacInventoryItem]] = [:]
        var skippedItems = 0
        if let baseItems = base.items as? NSDictionary {
            for (key, value) in baseItems {
                guard let uuid = key as? LinkpointBase.Uuid,
                      let list = value as? [LinkpointBase.InventoryItem] else { skippedItems += 1; continue }
                items[uuid.description] = list.map { item in
                    MacInventoryItem(
                        id: item.id.description,
                        parentId: item.parentId.description,
                        name: item.name,
                        assetType: Int(item.assetType),
                        invType: Int(item.invType),
                        description: item.description,
                        assetId: (item.assetId as? LinkpointBase.Uuid)?.description)
                }
            }
        }
        var loaded: Set<String> = []
        if let baseLoaded = base.loaded as? NSSet {
            for entry in baseLoaded {
                if let uuid = entry as? LinkpointBase.Uuid {
                    loaded.insert(uuid.description)
                }
            }
        }
        return (MacInventoryState(
            rootId: (base.rootId as? LinkpointBase.Uuid)?.description,
            folders: folders,
            items: items,
            loaded: loaded), skippedFolders, skippedItems)
    }
}


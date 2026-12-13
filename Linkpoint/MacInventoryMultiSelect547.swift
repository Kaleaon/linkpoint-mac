import Foundation

// Mirror cycle 547 (macOS) — Android PR #356
// "feat(inventory): add multi-select mode and bulk
// actions" (merge b281bbdf, head e39e1992, base
// bfc2a50d, 7 files +2054/-641), translated to macOS
// parameters: mouse + keyboard, resizable multi-window
// desktop UI, menu bar, macOS sandbox/file
// conventions. Never a copy of Android (long-press,
// checkbox rows, BackHandler, snackbar) or iOS
// (touch, single window).
//
// Android delta: immutable InventorySelectionState
// (enter/exit/toggle/selectAll/clear/retainValid),
// InventoryBulkCapabilities as the intersection of
// per-target actions (Move / Delete to Trash /
// Wear-Add / Detach / Share, no-copy transfer flag,
// protected-selection flag), protected-folder guard
// (protected system folders, root, Trash root
// typeDefault 14, Lost & Found root typeDefault 16),
// eligible bulk-move destinations (no Trash subtree,
// no selected-folder subtree), BulkInventoryResult
// with partial-failure tracking, five sequential bulk
// session ops with progress callbacks and 50 ms UDP
// pacing, one destructive confirm for bulk trash,
// completion summary; partial failure keeps the
// failed ids selected, full success exits the mode.
//
// Prior macOS credit, not duplicated: cycle 461
// inventory streaming/CRC, 463 buy sheet + safe
// unpack, 473 tabs/filters/sharing guards, 483
// parent-batch sort, 490 confirm-destructive policy,
// 499 Recent/Give, 500 batch fetch. Genuine gap:
// no multi-select state, bulk capability
// intersection, bulk plan/result or menu bulk
// actions. Live wiring is G-547-mac-1.
// UNVERIFIED-ON-APPLE (no Xcode); verdict G-547-mac-2.

/// Ordered multi-select state. Android stores a Set,
/// so its resolve/bulk order is nondeterministic;
/// macOS keeps click order (Finder-like) and dedupes.
struct MacInventorySelection547: Equatable {
    private(set) var isMultiSelectMode = false
    private(set) var selectedIds: [UUID] = []
    /// Shift-click / Shift-arrow range anchor.
    private(set) var anchorId: UUID?

    var selectedCount: Int { selectedIds.count }
    var hasSelection: Bool { !selectedIds.isEmpty }

    func contains(_ id: UUID) -> Bool {
        selectedIds.contains(id)
    }

    func enterMultiSelect(initialId: UUID? = nil)
        -> MacInventorySelection547 {
        var next = self
        next.isMultiSelectMode = true
        if let initialId {
            if !next.selectedIds.contains(initialId) {
                next.selectedIds.append(initialId)
            }
            next.anchorId = initialId
        }
        return next
    }

    func exitMultiSelect() -> MacInventorySelection547 {
        MacInventorySelection547()
    }

    /// Toggle forces multi-select mode (Android parity).
    func toggle(_ id: UUID) -> MacInventorySelection547 {
        var next = self
        next.isMultiSelectMode = true
        if let at = next.selectedIds.firstIndex(of: id) {
            next.selectedIds.remove(at: at)
        } else {
            next.selectedIds.append(id)
        }
        next.anchorId = id
        return next
    }

    /// Union with the visible rows, visible order kept
    /// for newly added ids (Android selectAll parity).
    func selectAll(visibleIds: [UUID])
        -> MacInventorySelection547 {
        var next = self
        next.isMultiSelectMode = true
        for id in visibleIds
        where !next.selectedIds.contains(id) {
            next.selectedIds.append(id)
        }
        return next
    }

    /// Clear keeps the mode (Android clearSelection).
    func clearSelection() -> MacInventorySelection547 {
        var next = self
        next.selectedIds = []
        next.anchorId = nil
        return next
    }

    /// Prune ids no longer present (Android retainValid).
    func retainValid(_ validIds: Set<UUID>)
        -> MacInventorySelection547 {
        let pruned = selectedIds.filter { validIds.contains($0) }
        guard pruned.count != selectedIds.count else {
            return self
        }
        var next = self
        next.selectedIds = pruned
        if let anchorId, !validIds.contains(anchorId) {
            next.anchorId = nil
        }
        return next
    }
}

/// macOS click modifiers on an inventory row.
enum MacInventoryClick547: Equatable {
    case plain, command, shift, commandShift
}

extension MacInventorySelection547 {
    /// Finder translation of Android tap/long-press:
    /// plain click replaces with a single selection
    /// (mode off), Command-click toggles, Shift-click
    /// selects the visible range from the anchor
    /// (replacing), Command-Shift-click unions it.
    /// A range with no usable anchor falls back to a
    /// plain click on the clicked row.
    func applyingClick(
        _ click: MacInventoryClick547,
        on id: UUID,
        visibleIds: [UUID]
    ) -> MacInventorySelection547 {
        switch click {
        case .plain:
            var next = MacInventorySelection547()
            next.selectedIds = [id]
            next.anchorId = id
            return next
        case .command:
            return toggle(id)
        case .shift, .commandShift:
            guard let anchorId,
                  let from = visibleIds.firstIndex(of: anchorId),
                  let to = visibleIds.firstIndex(of: id)
            else {
                return applyingClick(
                    .plain, on: id, visibleIds: visibleIds)
            }
            let range = Array(
                visibleIds[min(from, to)...max(from, to)])
            var next = self
            next.isMultiSelectMode = true
            if click == .shift {
                next.selectedIds = range
            } else {
                for rid in range
                where !next.selectedIds.contains(rid) {
                    next.selectedIds.append(rid)
                }
            }
            return next
        }
    }

    /// Keyboard: Command-A selects all visible rows,
    /// Escape exits the mode clearing the selection
    /// (Android BackHandler parity), Space toggles the
    /// focused row. Returns nil for unhandled keys.
    func applyingKey(
        _ key: MacInventoryKey547,
        focusedId: UUID?,
        visibleIds: [UUID]
    ) -> MacInventorySelection547? {
        switch key {
        case .selectAll:
            return selectAll(visibleIds: visibleIds)
        case .escape:
            return isMultiSelectMode ? exitMultiSelect() : nil
        case .toggleFocused:
            guard let focusedId else { return nil }
            return toggle(focusedId)
        }
    }
}

enum MacInventoryKey547: Equatable {
    case selectAll, escape, toggleFocused
}

/// One selected target with the per-target facts the
/// shell already resolves (cycles 473/499 guards).
struct MacInventoryBulkTarget547: Equatable {
    enum Kind: Equatable { case folder, item }
    var id: UUID
    var kind: Kind
    var isProtectedSystemFolder = false
    var isTrashRootFolder = false
    var isRootFolder = false
    /// Folder typeDefault; 14 = Trash, 16 = Lost & Found.
    var folderTypeDefault: Int?
    var isInTrash = false
    var canMove = false
    var canMoveToTrash = false
    var canShare = false
    var requiresNoCopyTransferConfirm = false
    /// Non-trashed wearable (asset 5/13) or attachable
    /// object (asset 6/49), resolved by the shell.
    var isWearableOrAttachable = false
    /// Worn non-body-part wearable or attached item.
    var isDetachable = false

    /// Android isProtectedForBulkDelete: protected
    /// system folder, root, Trash root, or a folder
    /// whose typeDefault is Trash/Lost & Found.
    var isProtectedForBulkDelete: Bool {
        guard kind == .folder else { return false }
        return isProtectedSystemFolder || isTrashRootFolder
            || isRootFolder || folderTypeDefault == 14
            || folderTypeDefault == 16
    }
}

/// Intersection of allowed bulk actions (Android
/// InventoryBulkCapabilities, same field order).
struct MacInventoryBulkCapabilities547: Equatable {
    var selectedCount = 0
    var canMove = false
    var canMoveToTrash = false
    var canWearOrAdd = false
    var canDetach = false
    var canShare = false
    var requiresNoCopyTransferConfirm = false
    var hasProtectedSelection = false

    var hasAnyAction: Bool {
        canMove || canMoveToTrash || canWearOrAdd
            || canDetach || canShare
    }
}

enum MacInventoryBulkAction547: String, Equatable,
    CaseIterable {
    case move, moveToTrash, wearOrAdd, detach, share

    /// Menu-bar / context-menu title. Bulk items stay
    /// present-but-disabled when not capable, never
    /// hidden (macOS menu convention).
    var menuTitle: String {
        switch self {
        case .move: return "Move…"
        case .moveToTrash: return "Move to Trash"
        case .wearOrAdd: return "Wear / Add"
        case .detach: return "Detach"
        case .share: return "Share…"
        }
    }

    /// Past-tense verb for the completion summary.
    var pastTense: String {
        switch self {
        case .move: return "Moved"
        case .moveToTrash: return "Trashed"
        case .wearOrAdd: return "Worn"
        case .detach: return "Detached"
        case .share: return "Shared"
        }
    }

    func isEnabled(
        _ caps: MacInventoryBulkCapabilities547
    ) -> Bool {
        switch self {
        case .move: return caps.canMove
        case .moveToTrash: return caps.canMoveToTrash
        case .wearOrAdd: return caps.canWearOrAdd
        case .detach: return caps.canDetach
        case .share: return caps.canShare
        }
    }
}

enum MacInventoryMultiSelect547 {
    static let folderTypeTrash = 14
    static let folderTypeLostAndFound = 16
    /// Android UDP_BULK_THROTTLE_MS.
    static let udpBulkThrottleMs = 50
    /// Android accumulates errors unbounded; cap the
    /// retained list (count still exact).
    static let maxRetainedErrors = 20

    /// Android bulkCapabilitiesFor, intersection rules:
    /// any protected folder kills move/trash/share;
    /// folders kill wear/detach; trashed or
    /// non-wearable items kill wear; non-detachable
    /// items kill detach; no-copy confirm only when
    /// share itself is allowed.
    static func bulkCapabilities(
        for targets: [MacInventoryBulkTarget547]
    ) -> MacInventoryBulkCapabilities547 {
        guard !targets.isEmpty else {
            return MacInventoryBulkCapabilities547()
        }
        var caps = MacInventoryBulkCapabilities547(
            selectedCount: targets.count,
            canMove: true, canMoveToTrash: true,
            canWearOrAdd: true, canDetach: true,
            canShare: true)
        var requiresNoCopy = false
        for target in targets {
            if target.isProtectedSystemFolder
                || target.isTrashRootFolder {
                caps.hasProtectedSelection = true
            }
            if target.isProtectedForBulkDelete {
                caps.hasProtectedSelection = true
                caps.canMove = false
                caps.canMoveToTrash = false
                caps.canShare = false
            }
            if !target.canMove { caps.canMove = false }
            if !target.canMoveToTrash {
                caps.canMoveToTrash = false
            }
            if !target.canShare { caps.canShare = false }
            if target.requiresNoCopyTransferConfirm {
                requiresNoCopy = true
            }
            switch target.kind {
            case .folder:
                caps.canWearOrAdd = false
                caps.canDetach = false
            case .item:
                if target.isInTrash
                    || !target.isWearableOrAttachable {
                    caps.canWearOrAdd = false
                }
                if !target.isDetachable {
                    caps.canDetach = false
                }
            }
        }
        caps.requiresNoCopyTransferConfirm =
            caps.canShare && requiresNoCopy
        return caps
    }

    /// Eligible bulk-move destinations: candidates
    /// outside the Trash subtree and outside every
    /// selected folder's subtree (self included), so
    /// a bulk move can never create a cycle. Each
    /// candidate carries its ancestor chain, root last.
    static func eligibleBulkMoveTargets(
        candidates: [(id: UUID, ancestors: [UUID])],
        trashFolderId: UUID?,
        selectedFolderIds: [UUID]
    ) -> [UUID] {
        candidates.compactMap { candidate in
            let chain = [candidate.id] + candidate.ancestors
            if let trashFolderId,
               chain.contains(trashFolderId) {
                return nil
            }
            if selectedFolderIds.contains(where: {
                chain.contains($0)
            }) {
                return nil
            }
            return candidate.id
        }
    }

    /// Sequential bulk plan: deduped in selection
    /// order, folders before items for move/trash/
    /// share (Android order), items only for
    /// wear/detach. Pacing: 50 ms between steps (never
    /// after the last) — for move/trash only on the
    /// UDP fallback (no InventoryAPIv3 cap or AIS
    /// disabled), for wear/detach/share always.
    static func bulkPlan(
        action: MacInventoryBulkAction547,
        targets: [MacInventoryBulkTarget547],
        aisAvailable: Bool
    ) -> MacInventoryBulkPlan547 {
        var seen = Set<UUID>()
        let unique = targets.filter { seen.insert($0.id).inserted }
        let ordered: [MacInventoryBulkTarget547]
        switch action {
        case .move, .moveToTrash, .share:
            ordered = unique.filter { $0.kind == .folder }
                + unique.filter { $0.kind == .item }
        case .wearOrAdd, .detach:
            ordered = unique.filter { $0.kind == .item }
        }
        let pace: Bool
        switch action {
        case .move, .moveToTrash:
            pace = !aisAvailable
        case .wearOrAdd, .detach, .share:
            pace = true
        }
        return MacInventoryBulkPlan547(
            action: action,
            stepIds: ordered.map(\.id),
            paceBetweenStepsMs: pace ? udpBulkThrottleMs : 0)
    }

    /// Android formatBulkActionSummary, verbatim.
    static func formatBulkActionSummary(
        actionPastTense: String, succeeded: Int, failed: Int
    ) -> String {
        let noun = succeeded == 1 ? "item" : "items"
        if failed == 0 && succeeded > 0 {
            return "\(actionPastTense) \(succeeded) \(noun)."
        }
        if succeeded > 0 && failed > 0 {
            return "\(actionPastTense) \(succeeded) \(noun) "
                + "(\(failed) failed)."
        }
        if failed > 0 {
            return "Failed for \(failed) "
                + "\(failed == 1 ? "item" : "items")."
        }
        return "No items were changed."
    }

    /// Completion reducer (Android runBulkOperation):
    /// full success exits the mode; partial failure
    /// keeps exactly the failed ids selected, in
    /// selection order, mode still on.
    static func selectionAfterBulk(
        _ selection: MacInventorySelection547,
        result: MacInventoryBulkResult547
    ) -> MacInventorySelection547 {
        guard result.hasFailures else {
            return selection.exitMultiSelect()
        }
        let failed = Set(result.failedIds)
        var next = selection.retainValid(failed)
        if !next.isMultiSelectMode {
            next = next.enterMultiSelect()
        }
        return next
    }
}

struct MacInventoryBulkPlan547: Equatable {
    var action: MacInventoryBulkAction547
    var stepIds: [UUID]
    var paceBetweenStepsMs: Int

    var total: Int { stepIds.count }
    /// Progress label denominator/numerator pair the
    /// key window shows while busy; nil when idle.
    func progress(done: Int) -> (done: Int, total: Int)? {
        guard total > 0, done >= 0, done <= total else {
            return nil
        }
        return (done, total)
    }
}

/// Android BulkInventoryResult + bounded errors.
struct MacInventoryBulkResult547: Equatable {
    var succeeded = 0
    var failed = 0
    var failedIds: [UUID] = []
    var errors: [String] = []

    var total: Int { succeeded + failed }
    var allSucceeded: Bool { failed == 0 && succeeded > 0 }
    var hasFailures: Bool { failed > 0 }

    mutating func recordSuccess() { succeeded += 1 }

    mutating func recordFailure(id: UUID, message: String) {
        failed += 1
        if !failedIds.contains(id) { failedIds.append(id) }
        if errors.count
            < MacInventoryMultiSelect547.maxRetainedErrors {
            errors.append(message)
        }
    }
}

/// Menu/confirm gate for one bulk action in the key
/// window. One confirm for bulk trash (never the
/// default button, cycle 490), one no-copy confirm
/// for share; a busy bulk op disables re-entry
/// synchronously (Android sets its busy flag inside
/// the launched coroutine, so a double-tap can race).
struct MacInventoryBulkGate547: Equatable {
    var isBusy = false

    enum Decision: Equatable {
        case run, confirmTrash, confirmNoCopyShare
        case disabledNotCapable, disabledBusy
    }

    func decision(
        action: MacInventoryBulkAction547,
        caps: MacInventoryBulkCapabilities547
    ) -> Decision {
        if isBusy { return .disabledBusy }
        guard action.isEnabled(caps) else {
            return .disabledNotCapable
        }
        if action == .moveToTrash { return .confirmTrash }
        if action == .share
            && caps.requiresNoCopyTransferConfirm {
            return .confirmNoCopyShare
        }
        return .run
    }
}

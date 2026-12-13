// Mirror cycle 547 pinned vectors —
// MacInventoryMultiSelect547. Android PR #356
// inventory multi-select + bulk actions, pinned on
// macOS parameters (Command/Shift-click ranges,
// Command-A/Escape/Space, menu-bar bulk items
// present-but-disabled, one trash confirm never
// default). UNVERIFIED-ON-APPLE until the first
// Xcode run.

import Foundation

enum MacInventoryMultiSelect547Vectors {
    static func pinnedVectors547() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias P = MacInventoryMultiSelect547
        typealias Sel = MacInventorySelection547
        typealias Tgt = MacInventoryBulkTarget547

        let a = UUID(), b = UUID(), c = UUID(), d = UUID()
        let visible = [a, b, c, d]

        // Selection state transitions (Android parity).
        let empty = Sel()
        check("emptyOff", !empty.isMultiSelectMode
            && !empty.hasSelection && empty.selectedCount == 0)
        let entered = empty.enterMultiSelect(initialId: b)
        check("enterInitial", entered.isMultiSelectMode
            && entered.selectedIds == [b]
            && entered.anchorId == b)
        check("enterNoInitial",
            empty.enterMultiSelect().selectedIds.isEmpty)
        let toggled = entered.toggle(c).toggle(b)
        check("toggleOrder", toggled.selectedIds == [c]
            && toggled.isMultiSelectMode)
        check("toggleForcesMode",
            empty.toggle(a).isMultiSelectMode)
        let all = entered.selectAll(visibleIds: visible)
        check("selectAllUnion", all.selectedIds == [b, a, c, d])
        let cleared = all.clearSelection()
        check("clearKeepsMode", cleared.isMultiSelectMode
            && cleared.selectedIds.isEmpty
            && cleared.anchorId == nil)
        let pruned = all.retainValid([a, d])
        check("retainValid", pruned.selectedIds == [a, d])
        check("retainValidNoop", all.retainValid(
            Set(visible)) == all)
        check("exitClears", all.exitMultiSelect() == Sel())

        // macOS click translation.
        let plain = all.applyingClick(
            .plain, on: c, visibleIds: visible)
        check("plainReplaces", !plain.isMultiSelectMode
            && plain.selectedIds == [c] && plain.anchorId == c)
        let cmd = plain.applyingClick(
            .command, on: a, visibleIds: visible)
        check("cmdToggles", cmd.isMultiSelectMode
            && cmd.selectedIds == [c, a])
        let ranged = plain.applyingClick(
            .shift, on: a, visibleIds: visible)
        check("shiftRange", ranged.selectedIds == [a, b, c]
            && ranged.isMultiSelectMode)
        let union = cmd.applyingClick(
            .commandShift, on: d, visibleIds: visible)
        check("cmdShiftUnion", union.selectedIds == [c, a, d])
        let noAnchor = Sel().applyingClick(
            .shift, on: b, visibleIds: visible)
        check("shiftNoAnchorPlain", noAnchor.selectedIds == [b]
            && !noAnchor.isMultiSelectMode)

        // Keyboard.
        check("cmdA", empty.applyingKey(
            .selectAll, focusedId: nil,
            visibleIds: visible)?.selectedIds == visible)
        check("escapeExits", all.applyingKey(
            .escape, focusedId: nil,
            visibleIds: visible) == Sel())
        check("escapeIdleNil", empty.applyingKey(
            .escape, focusedId: nil, visibleIds: visible) == nil)
        check("spaceToggles", entered.applyingKey(
            .toggleFocused, focusedId: d,
            visibleIds: visible)?.selectedIds == [b, d])
        check("spaceNoFocusNil", entered.applyingKey(
            .toggleFocused, focusedId: nil,
            visibleIds: visible) == nil)

        // Bulk capability intersection.
        func item(
            _ id: UUID, trash: Bool = false,
            wear: Bool = true, detach: Bool = false,
            share: Bool = true, noCopy: Bool = false
        ) -> Tgt {
            Tgt(id: id, kind: .item, isInTrash: trash,
                canMove: true, canMoveToTrash: true,
                canShare: share,
                requiresNoCopyTransferConfirm: noCopy,
                isWearableOrAttachable: wear,
                isDetachable: detach)
        }
        check("capsEmpty", P.bulkCapabilities(for: [])
            == MacInventoryBulkCapabilities547())
        let wearCaps = P.bulkCapabilities(
            for: [item(a), item(b)])
        check("capsWear", wearCaps.canWearOrAdd
            && wearCaps.canMove && wearCaps.canMoveToTrash
            && wearCaps.canShare && !wearCaps.canDetach
            && wearCaps.selectedCount == 2
            && wearCaps.hasAnyAction)
        let detachCaps = P.bulkCapabilities(for: [
            item(a, detach: true), item(b, detach: true)])
        check("capsDetach", detachCaps.canDetach)
        check("capsTrashKillsWear", !P.bulkCapabilities(
            for: [item(a), item(b, trash: true)]).canWearOrAdd)
        check("capsNoCopy", P.bulkCapabilities(
            for: [item(a, noCopy: true)])
            .requiresNoCopyTransferConfirm)
        check("capsNoCopyNeedsShare", !P.bulkCapabilities(
            for: [item(a, share: false, noCopy: true)])
            .requiresNoCopyTransferConfirm)
        let folder = Tgt(
            id: c, kind: .folder, canMove: true,
            canMoveToTrash: true, canShare: true)
        let folderCaps = P.bulkCapabilities(
            for: [folder, item(a, detach: true)])
        check("capsFolderKillsWearDetach",
            !folderCaps.canWearOrAdd && !folderCaps.canDetach
            && folderCaps.canMove && folderCaps.canShare)
        for protected in [
            Tgt(id: d, kind: .folder,
                isProtectedSystemFolder: true, canMove: true,
                canMoveToTrash: true, canShare: true),
            Tgt(id: d, kind: .folder, isRootFolder: true,
                canMove: true, canMoveToTrash: true,
                canShare: true),
            Tgt(id: d, kind: .folder, folderTypeDefault: 14,
                canMove: true, canMoveToTrash: true,
                canShare: true),
            Tgt(id: d, kind: .folder, folderTypeDefault: 16,
                canMove: true, canMoveToTrash: true,
                canShare: true),
        ] {
            let caps = P.bulkCapabilities(for: [protected])
            check("capsProtected-\(protected.folderTypeDefault ?? -1)",
                caps.hasProtectedSelection && !caps.canMove
                && !caps.canMoveToTrash && !caps.canShare)
        }
        check("typeConstants", P.folderTypeTrash == 14
            && P.folderTypeLostAndFound == 16
            && P.udpBulkThrottleMs == 50)

        // Eligible bulk-move destinations.
        let trash = UUID(), root = UUID()
        let dest = P.eligibleBulkMoveTargets(
            candidates: [
                (id: a, ancestors: [root]),
                (id: b, ancestors: [trash, root]),
                (id: c, ancestors: [root]),
                (id: d, ancestors: [c, root]),
                (id: trash, ancestors: [root]),
            ],
            trashFolderId: trash, selectedFolderIds: [c])
        check("eligibleDests", dest == [a])

        // Bulk plan ordering, dedupe, pacing.
        let mixed = [item(a), folder, item(a), item(b)]
        let movePlan = P.bulkPlan(
            action: .move, targets: mixed, aisAvailable: false)
        check("planFoldersFirstDedupe",
            movePlan.stepIds == [c, a, b]
            && movePlan.paceBetweenStepsMs == 50
            && movePlan.total == 3)
        check("planAisNoPace", P.bulkPlan(
            action: .moveToTrash, targets: mixed,
            aisAvailable: true).paceBetweenStepsMs == 0)
        let wearPlan = P.bulkPlan(
            action: .wearOrAdd, targets: mixed,
            aisAvailable: true)
        check("planWearItemsOnlyPaced",
            wearPlan.stepIds == [a, b]
            && wearPlan.paceBetweenStepsMs == 50)
        check("planShareAlwaysPaced", P.bulkPlan(
            action: .share, targets: mixed,
            aisAvailable: true).paceBetweenStepsMs == 50)
        check("progressBounds", movePlan.progress(done: 1)?.total == 3
            && movePlan.progress(done: 4) == nil
            && movePlan.progress(done: -1) == nil)

        // Result, summary, completion reducer.
        var result = MacInventoryBulkResult547()
        result.recordSuccess()
        result.recordFailure(id: b, message: "no")
        result.recordFailure(id: b, message: "again")
        check("resultCounts", result.succeeded == 1
            && result.failed == 2 && result.total == 3
            && result.failedIds == [b]
            && result.hasFailures && !result.allSucceeded)
        var many = MacInventoryBulkResult547()
        for _ in 0..<25 {
            many.recordFailure(id: UUID(), message: "x")
        }
        check("errorsCapped", many.failed == 25
            && many.errors.count == P.maxRetainedErrors)
        check("summaryOk", P.formatBulkActionSummary(
            actionPastTense: "Moved", succeeded: 1, failed: 0)
            == "Moved 1 item.")
        check("summaryPartial", P.formatBulkActionSummary(
            actionPastTense: "Trashed", succeeded: 3, failed: 1)
            == "Trashed 3 items (1 failed).")
        check("summaryAllFailed", P.formatBulkActionSummary(
            actionPastTense: "Shared", succeeded: 0, failed: 1)
            == "Failed for 1 item.")
        check("summaryNone", P.formatBulkActionSummary(
            actionPastTense: "Worn", succeeded: 0, failed: 0)
            == "No items were changed.")
        let afterPartial = P.selectionAfterBulk(all, result: result)
        check("afterPartialKeepsFailed",
            afterPartial.isMultiSelectMode
            && afterPartial.selectedIds == [b])
        var okResult = MacInventoryBulkResult547()
        okResult.recordSuccess()
        check("afterSuccessExits",
            P.selectionAfterBulk(all, result: okResult) == Sel())

        // Menu gate: present-but-disabled, confirms, busy.
        let gate = MacInventoryBulkGate547()
        check("gateTrashConfirm", gate.decision(
            action: .moveToTrash, caps: wearCaps) == .confirmTrash)
        check("gateMoveRuns", gate.decision(
            action: .move, caps: wearCaps) == .run)
        check("gateDetachDisabled", gate.decision(
            action: .detach, caps: wearCaps)
            == .disabledNotCapable)
        check("gateNoCopyConfirm", gate.decision(
            action: .share,
            caps: P.bulkCapabilities(for: [item(a, noCopy: true)]))
            == .confirmNoCopyShare)
        check("gateBusy", MacInventoryBulkGate547(isBusy: true)
            .decision(action: .move, caps: wearCaps)
            == .disabledBusy)
        check("menuTitles", MacInventoryBulkAction547.allCases
            .map(\.menuTitle) == [
                "Move…", "Move to Trash", "Wear / Add",
                "Detach", "Share…",
            ])
        check("pastTenses", MacInventoryBulkAction547.allCases
            .map(\.pastTense) == [
                "Moved", "Trashed", "Worn", "Detached", "Shared",
            ])

        return failures
    }
}

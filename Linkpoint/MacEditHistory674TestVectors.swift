import Foundation

// MARK: - Edit-history vectors (mirror cycle 674)
//
// Pins the Android PR #1037 EditHistoryStack contract as
// translated into MacEditHistoryStack674, plus the macOS
// Edit-menu title policy. Pure value checks; the menu
// wiring is covered by the python replica in the cycle
// record. UNVERIFIED-ON-APPLE.

enum MacEditHistory674TestVectors {

    static func runAll() -> Bool {
        typealias Stack = MacEditHistoryStack674<Int>

        // Empty stack: nothing to undo/redo, no current.
        var stack = Stack()
        if !stack.isEmpty || stack.current != nil { return false }
        if stack.canUndo || stack.canRedo { return false }
        if stack.undoCount != 0 || stack.redoCount != 0 { return false }
        if stack.undo() != nil || stack.redo() != nil { return false }
        if stack.maxCapacity != 50 { return false }

        // Push + dedupe of consecutive identical snapshots.
        stack.push(1)
        stack.push(1)
        stack.push(2)
        stack.push(3)
        if stack.current != 3 || stack.undoCount != 2 { return false }
        if !stack.canUndo || stack.canRedo { return false }

        // Undo walks back to the baseline, then stops.
        if stack.undo() != 2 || stack.current != 2 { return false }
        if stack.redoCount != 1 || !stack.canRedo { return false }
        if stack.undo() != 1 || stack.canUndo { return false }
        if stack.undo() != nil || stack.current != 1 { return false }

        // Redo re-applies; a fresh push truncates the redo branch.
        if stack.redo() != 2 { return false }
        stack.push(9)
        if stack.current != 9 || stack.canRedo || stack.redoCount != 0 { return false }
        if stack.undo() != 2 || stack.undo() != 1 { return false }
        if stack.redo() != 2 || stack.redo() != 9 || stack.redo() != nil { return false }

        // recordTransition: no-op records nothing; an atomic
        // edit on an empty stack seeds the baseline.
        var studio = Stack()
        studio.recordTransition(before: 5, after: 5)
        if !studio.isEmpty { return false }
        studio.recordTransition(before: 5, after: 6)
        if studio.current != 6 || studio.undoCount != 1 { return false }
        if studio.undo() != 5 { return false }
        // Diverged current (5) re-recorded: before is not
        // re-seeded (stack non-empty), after pushes and the
        // redo branch (6) is truncated.
        studio.recordTransition(before: 5, after: 7)
        if studio.current != 7 || studio.canRedo { return false }
        if studio.undo() != 5 || studio.canUndo { return false }

        // Capacity eviction: 50 transitions max, baseline
        // slides forward, undo stops at the oldest retained.
        var capped = Stack(maxCapacity: 3)
        for value in 1...6 { capped.push(value) }
        if capped.current != 6 || capped.undoCount != 3 { return false }
        if capped.undo() != 5 || capped.undo() != 4 || capped.undo() != 3 { return false }
        if capped.canUndo || capped.undo() != nil { return false }
        if capped.redoCount != 3 { return false }

        // Default capacity really is 50 undo steps.
        var full = Stack()
        for value in 0...60 { full.push(value) }
        if full.undoCount != 50 || full.current != 60 { return false }

        // Clear resets everything.
        full.clear()
        if !full.isEmpty || full.current != nil || full.canUndo { return false }

        // Edit-menu titles (macOS parameters).
        if MacEditHistoryMenu674.undoTitle(undoCount: 0) != "Undo Edit" { return false }
        if MacEditHistoryMenu674.undoTitle(undoCount: 1) != "Undo Edit" { return false }
        if MacEditHistoryMenu674.undoTitle(undoCount: 50) != "Undo Edit (50 steps)" { return false }
        if MacEditHistoryMenu674.redoTitle(redoCount: 2) != "Redo Edit (2 steps)" { return false }

        return true
    }
}

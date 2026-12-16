import Combine
import Foundation
import SwiftUI

// MacEditHistory674.swift — mirror cycle 674 (macOS leg).
//
// Origin: Android PR #1037 (in the d70978d5..1038eb43 range)
// "precision slider controls and 50-step studio undo/redo" —
// the bounded EditHistoryStack<T> snapshot history the
// Android Build/Appearance studios record edits into:
// 50 undoable transitions by default, oldest entries evicted
// past capacity, any redo branch truncated by a new edit,
// consecutive identical snapshots deduplicated, and a
// recordTransition(before:after:) convenience for atomic
// studio edits.
//
// macOS translation, never an iOS/Android copy: the phone
// studio's on-screen undo/redo buttons become the desktop
// Edit menu — Cmd-Z / Cmd-Shift-Z via a SwiftUI Commands
// group that replaces the standard undo/redo group, menu
// titles carrying the step counts, items disabled at the
// ends of the stack. The stack itself is a value type a
// studio window owns per document/window (multi-window:
// each window's history is independent, nothing global);
// the ObservableObject controller is the per-window owner a
// studio view binds its menu state to. Mouse + keyboard
// first; no touch gestures, no drawer, no bottom sheet.
//
// Honest gap: no mac studio (Build/Appearance) records into
// this stack yet — the policy, controller, and menu group
// land this cycle, studio adoption is G-674-mac-1.
// UNVERIFIED-ON-APPLE (no Xcode on the build host).

/// Bounded undo/redo history of immutable snapshots,
/// mirroring Android `EditHistoryStack<T>` semantics
/// exactly: stores up to `maxCapacity + 1` snapshots
/// (baseline plus one per undoable transition).
struct MacEditHistoryStack674<Element: Equatable> {

    static var defaultCapacity: Int { 50 }

    let maxCapacity: Int
    private var entries: [Element] = []
    private var cursor: Int = -1

    init(maxCapacity: Int = MacEditHistoryStack674.defaultCapacity) {
        precondition(maxCapacity >= 1,
                     "maxCapacity must be >= 1, was \(maxCapacity)")
        self.maxCapacity = maxCapacity
    }

    /// True when at least one prior snapshot can be restored.
    var canUndo: Bool { cursor > 0 }

    /// True when at least one undone snapshot can be re-applied.
    var canRedo: Bool { cursor >= 0 && cursor < entries.count - 1 }

    /// Number of undo steps currently available.
    var undoCount: Int { cursor > 0 ? cursor : 0 }

    /// Number of redo steps currently available.
    var redoCount: Int {
        cursor >= 0 ? max(0, entries.count - 1 - cursor) : 0
    }

    /// The snapshot at the current cursor, or nil when empty.
    var current: Element? {
        entries.indices.contains(cursor) ? entries[cursor] : nil
    }

    var isEmpty: Bool { entries.isEmpty }

    /// Append a snapshot at the cursor, truncating any redo
    /// entries ahead of it and evicting the oldest entry if
    /// the undo step count would exceed `maxCapacity`.
    /// Consecutive identical snapshots are ignored so
    /// repeated no-op edits do not pollute history.
    mutating func push(_ snapshot: Element) {
        if entries.indices.contains(cursor), entries[cursor] == snapshot {
            return
        }
        while entries.count - 1 > cursor {
            entries.removeLast()
        }
        entries.append(snapshot)
        cursor = entries.count - 1
        let maxStoredSnapshots = maxCapacity + 1
        while entries.count > maxStoredSnapshots {
            entries.removeFirst()
            cursor = max(0, cursor - 1)
        }
    }

    /// Record an atomic transition from `before` to `after`:
    /// seeds `before` when the stack is empty, then pushes
    /// `after` if it differs. A no-op transition records
    /// nothing.
    mutating func recordTransition(before: Element, after: Element) {
        if before == after { return }
        if isEmpty {
            push(before)
        }
        push(after)
    }

    /// Move the cursor back one step and return the restored
    /// snapshot, or nil when `canUndo` is false.
    mutating func undo() -> Element? {
        guard canUndo else { return nil }
        cursor -= 1
        return entries[cursor]
    }

    /// Move the cursor forward one step and return the
    /// re-applied snapshot, or nil when `canRedo` is false.
    mutating func redo() -> Element? {
        guard canRedo else { return nil }
        cursor += 1
        return entries[cursor]
    }

    /// Clear all snapshots and reset the cursor.
    mutating func clear() {
        entries.removeAll()
        cursor = -1
    }
}

/// Edit-menu policy for the stack (macOS parameters): the
/// titles a studio window's Edit menu shows, with the
/// available step count appended once more than one step
/// exists, and the enablement gates. Pure value logic so
/// the vectors can pin it without a running app.
enum MacEditHistoryMenu674 {

    static func undoTitle(undoCount: Int) -> String {
        undoCount > 1 ? "Undo Edit (\(undoCount) steps)" : "Undo Edit"
    }

    static func redoTitle(redoCount: Int) -> String {
        redoCount > 1 ? "Redo Edit (\(redoCount) steps)" : "Redo Edit"
    }
}

/// Per-window owner a studio view binds to: wraps the value
/// stack, publishes a revision counter so SwiftUI menu
/// enablement refreshes, and returns restored snapshots for
/// the view to apply. One controller per studio window —
/// histories never leak across windows.
final class MacEditHistoryController674<Element: Equatable>: ObservableObject {

    @Published private(set) var revision: Int = 0
    private var stack: MacEditHistoryStack674<Element>

    init(maxCapacity: Int = MacEditHistoryStack674<Element>.defaultCapacity) {
        stack = MacEditHistoryStack674(maxCapacity: maxCapacity)
    }

    var canUndo: Bool { stack.canUndo }
    var canRedo: Bool { stack.canRedo }
    var undoCount: Int { stack.undoCount }
    var redoCount: Int { stack.redoCount }
    var current: Element? { stack.current }

    func push(_ snapshot: Element) {
        stack.push(snapshot)
        revision += 1
    }

    func recordTransition(before: Element, after: Element) {
        stack.recordTransition(before: before, after: after)
        revision += 1
    }

    @discardableResult
    func undo() -> Element? {
        let restored = stack.undo()
        if restored != nil { revision += 1 }
        return restored
    }

    @discardableResult
    func redo() -> Element? {
        let restored = stack.redo()
        if restored != nil { revision += 1 }
        return restored
    }

    func clear() {
        stack.clear()
        revision += 1
    }
}

/// The desktop Edit-menu group: replaces the standard
/// undo/redo group for a studio scene, Cmd-Z undo and
/// Cmd-Shift-Z redo, disabled at the stack ends. The
/// closures apply the restored snapshot in the owning
/// window; the controller only tracks history.
struct MacEditHistoryCommands674<Element: Equatable>: Commands {

    @ObservedObject var controller: MacEditHistoryController674<Element>
    let applyUndo: (Element) -> Void
    let applyRedo: (Element) -> Void

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button(MacEditHistoryMenu674.undoTitle(undoCount: controller.undoCount)) {
                if let restored = controller.undo() { applyUndo(restored) }
            }
            .keyboardShortcut("z", modifiers: .command)
            .disabled(!controller.canUndo)

            Button(MacEditHistoryMenu674.redoTitle(redoCount: controller.redoCount)) {
                if let restored = controller.redo() { applyRedo(restored) }
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(!controller.canRedo)
        }
    }
}

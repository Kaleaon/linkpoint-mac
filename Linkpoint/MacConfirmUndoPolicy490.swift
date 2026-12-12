import Foundation

// MARK: - Confirm-destructive + 5s Undo (mirror cycle 490)
//
// Android PR #177(a) (merge f9413493, shipped v2.0.0.346):
// irreversible server / session / credential / cache-root
// actions sit behind a standard confirmation dialog
// (ConfirmDestructiveDialog), and local resets capture a
// pre-reset snapshot and offer a 5-second Undo
// (UNDO_SNACKBAR_TIMEOUT_MS = 5_000, showUndoSnackbar).
// PR #177(b) parcel-admin gating is the NEXT cycle and is
// deliberately absent here.
//
// macOS translation (mouse + keyboard, multi-window, menu
// bar — never a copy of the Android touch form):
//   * Confirmation is a window-attached alert on the window
//     that owns the action. Cancel is the cancel-role
//     button (Escape); the destructive button is NEVER the
//     default action, so Return can never confirm a
//     destructive action. (The account hub's Log Out used
//     to own .defaultAction — cycle 490 removes that.)
//   * The 48dp Android touch target does not translate;
//     macOS pointer targets use the banner button floor
//     below instead.
//   * Undo is a non-modal banner at the bottom-trailing
//     corner of the OWNING window only, plus Edit > Undo
//     (Command-Z) while the offer is live in that window.
//     Multi-window rule: an offer belongs to the window
//     that made the reset; Command-Z in another window
//     must never consume it. There is no app-global
//     snackbar host (Android's LocalSnackbarHostState is
//     a single-window-shell shape).
//   * One pending offer per window: beginning a new offer
//     replaces the old one (Android dismisses the current
//     snackbar first). The replaced offer can no longer
//     be undone.
//   * Generation tokens: a timer armed for an earlier
//     offer must never expire a later one. Android's
//     dismiss job dismisses whatever snackbar is current
//     when it fires — that defect is not copied; expiry
//     here is generation-checked.
//   * Snapshot BEFORE the reset, restore verbatim on
//     Undo; expiry is a no-op (the reset stands).

/// Actions that must be confirmed before they run
/// (Android #177(a) confirm list, macOS surfaces).
enum MacGuardedAction490: String, CaseIterable {
    case logOut
    case removeSavedAccount
    case clearCacheBucket
    case clearAllCaches
    case clearSavedPasswords
    case deleteObject
    case deletePoseFile
    case deleteAoSet
    case rotateMcpToken
    case clearMcpAuditLog
    case clearShaderCache
}

/// Local resets that run immediately but offer Undo
/// (Android #177(a) Undo list).
enum MacUndoableReset490: String, CaseIterable {
    case deleteContact
    case clearBugReports
    case resetControlDefaults
    case clearPadBindings
    case resetShapeNeutral
    case resetPoserAll
}

/// How a destructive-ish action is guarded.
enum MacActionGuard490: Equatable {
    case confirm
    case undoOffer
}

enum MacConfirmUndoPolicy490 {
    /// Android UNDO_SNACKBAR_TIMEOUT_MS = 5_000.
    static let undoWindowSeconds: Double = 5.0

    /// Pointer-target floor for the Undo banner button
    /// (macOS points; Android's 48dp is a touch rule and
    /// is not copied).
    static let undoBannerMinButtonHeightPt: Double = 28.0

    /// The destructive button is never Return's action.
    static let confirmIsDefaultAction = false

    /// Undo banner placement: bottom-trailing of the
    /// owning window, never app-global.
    static let undoPlacement = "bottomTrailingOwningWindow"

    /// Command-Z reaches the offer only in its own
    /// window and only while it is live.
    static let undoShortcutScope = "owningWindowWhileLive"

    static func guardKind(
        for action: MacGuardedAction490
    ) -> MacActionGuard490 {
        _ = action
        return .confirm
    }

    static func guardKind(
        for reset: MacUndoableReset490
    ) -> MacActionGuard490 {
        _ = reset
        return .undoOffer
    }

    /// Fail-safe for an unclassified action key: an
    /// unknown destructive action confirms first rather
    /// than running unguarded.
    static func guardKind(forActionKey key: String) -> MacActionGuard490 {
        if MacUndoableReset490(rawValue: key) != nil {
            return .undoOffer
        }
        return .confirm
    }

    // MARK: Copy (Android strings, macOS wording)

    static let logOutTitle = "Log Out?"
    static let logOutMessage =
        "Disconnect from the current Second Life / OpenSim "
        + "session and return to the login screen?"
    static let logOutConfirmLabel = "Log Out"
    static let cancelLabel = "Cancel"
    static let undoLabel = "Undo"

    static func removeSavedAccountTitle(name: String) -> String {
        "Remove \(name)?"
    }

    static func removeSavedAccountMessage(gridLabel: String) -> String {
        "Removes the saved profile on \(gridLabel) and its "
            + "Keychain password hash, if any. This cannot "
            + "be undone."
    }

    static func clearCacheBucketTitle(label: String) -> String {
        "Clear \(label) Cache?"
    }

    static func clearCacheBucketMessage(label: String) -> String {
        "Deletes all cached files in \(label). Assets will "
            + "be re-downloaded as needed."
    }

    static func deletePoseFileTitle(name: String) -> String {
        "Delete pose \"\(name)\"?"
    }

    static let deletePoseFileMessage =
        "Deletes the saved pose file for this account. "
        + "This cannot be undone."

    static let resetControlDefaultsUndoMessage =
        "Reset keyboard and gamepad bindings to defaults"
}

/// One live Undo offer. Times are seconds on any
/// monotonic clock the caller supplies (tests drive
/// them directly; the shell passes system uptime).
struct MacUndoOffer490: Equatable {
    let generation: Int
    let message: String
    let deadline: Double
}

/// Per-window Undo offer state machine: at most one
/// pending offer, generation-checked expiry.
struct MacUndoOfferState490: Equatable {
    private(set) var offer: MacUndoOffer490?
    private(set) var nextGeneration: Int = 1

    /// Begin an offer, replacing any pending one (the
    /// replaced offer can no longer be undone). Returns
    /// the new offer's generation for timer arming.
    @discardableResult
    mutating func begin(message: String, now: Double) -> Int {
        let generation = nextGeneration
        nextGeneration += 1
        offer = MacUndoOffer490(
            generation: generation,
            message: message,
            deadline: now + MacConfirmUndoPolicy490.undoWindowSeconds)
        return generation
    }

    func isLive(now: Double) -> Bool {
        guard let offer else { return false }
        return now < offer.deadline
    }

    func remainingSeconds(now: Double) -> Double {
        guard let offer else { return 0 }
        return max(0, offer.deadline - now)
    }

    /// Consume the offer for Undo. True only while live;
    /// at or past the deadline the reset stands and the
    /// offer is cleared.
    mutating func undo(now: Double) -> Bool {
        guard let current = offer else { return false }
        offer = nil
        return now < current.deadline
    }

    /// Timer expiry. Only the generation the timer was
    /// armed for can expire, and only at/past its
    /// deadline — a stale timer never kills a newer
    /// offer (the Android defect not copied).
    @discardableResult
    mutating func expire(generation: Int, now: Double) -> Bool {
        guard let current = offer,
              current.generation == generation,
              now >= current.deadline else { return false }
        offer = nil
        return true
    }

    mutating func dismiss() {
        offer = nil
    }
}

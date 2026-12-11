import Foundation

// MARK: - Teleport Back / Forward history (mirror cycle 184, Android c1c850b5)
//
// The macOS translation of the Android Radar parity chunk's
// teleport-history state machine (`ViewerSession.kt`:
// `recordDepartureForHistory`, `currentLocationSnapshot`,
// `teleportBack`, `teleportForward`; `Models.kt`:
// `TeleportHistoryEntry`, `TeleportHistoryState`) — never a copy
// of the iOS shell (iOS has its own repo and its own leg).
//
// macOS parameters throughout: the history is session-scoped
// state held by `MacRadarSessionAdapter`; Back / Forward are
// menu items in the window chrome (History menu, ⌘[ / ⌘]) plus
// toolbar buttons, enabled from `canGoBack` / `canGoForward` —
// never a bottom-sheet chip row. The pure transitions here are
// the state machine; the adapter performs the teleport.
//
// Rules, verbatim from Android:
// - 32-entry cap on both stacks (`takeLast(32)`).
// - 1 m dedupe: a departure within 1 m on every axis of the
//   last back entry (same region handle) does NOT push — but it
//   still clears the forward stack.
// - A new departure clears the forward stack.
// - Back / Forward pop/push symmetrically and teleport with
//   `recordHistory = false`, so navigating does not record the
//   navigation itself as a departure.
// - A failed Back/Forward attempt still consumes the step:
//   the stacks mutate BEFORE the teleport attempt (F184-3 —
//   recorded, not fixed here; see `docs/RADAR-PARITY-MACOS.md`).
//
// FIRST XCODE BUILD items (correct in this file only — no Xcode
// on this VM, Apple proof pending): none — this file is
// Foundation-only and vector-verified (cycle 184, R63).

/// One departure/arrival snapshot in the session's Teleport
/// Back / Forward navigation stack — Android
/// `TeleportHistoryEntry` (`Models.kt`).
struct MacTeleportHistoryEntry: Equatable {
    var regionName: String
    var regionHandle: Int64
    var x: Float
    var y: Float
    var z: Float
    var timestampMs: Int64
}

/// Session-scoped Teleport Back / Forward navigation state —
/// Android `TeleportHistoryState` (`Models.kt`).
struct MacTeleportHistoryState: Equatable {
    var backStack: [MacTeleportHistoryEntry] = []
    var forwardStack: [MacTeleportHistoryEntry] = []
    /// Recent teleport locations (mirror cycle 448, Android
    /// 5959400e Models.kt D residual) — independent of the
    /// back/forward stacks; every transition copies the state,
    /// so it is preserved untouched by Back/Forward navigation.
    var recentLocations: [MacTeleportHistoryEntry] = []

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }
}

/// Pure Teleport Back / Forward transitions — Android
/// `ViewerSession.kt`, transliterated. The caller supplies the
/// current location snapshot (or `nil` when the region is
/// unknown); the functions never read a session.
enum MacTeleportHistory {
    /// Maximum entries kept on either stack.
    static let maxEntries = 32
    /// Departures closer than this on every axis count as the
    /// same spot (no push, forward still cleared).
    static let dedupeMeters: Float = 1

    /// Record a departure: push the current location onto the
    /// back stack and clear the forward stack — unless the
    /// current spot is within 1 m of the last back entry in the
    /// same region, in which case only the forward stack is
    /// cleared. A `nil` snapshot records nothing.
    static func recordDeparture(
        _ state: MacTeleportHistoryState,
        current: MacTeleportHistoryEntry?
    ) -> MacTeleportHistoryState {
        guard let snap = current else { return state }
        var next = state
        if let last = state.backStack.last,
           last.regionHandle == snap.regionHandle,
           abs(last.x - snap.x) < dedupeMeters,
           abs(last.y - snap.y) < dedupeMeters,
           abs(last.z - snap.z) < dedupeMeters {
            next.forwardStack = []
        } else {
            next.backStack = Array((state.backStack + [snap]).suffix(maxEntries))
            next.forwardStack = []
        }
        return next
    }

    /// Navigate one step backward. Returns the new state and
    /// the entry to teleport to (`nil` when the back stack is
    /// empty). The state mutates BEFORE the teleport attempt —
    /// a failed attempt still consumes the step (F184-3).
    /// The current location is pushed onto the forward stack so
    /// Forward can return to it.
    static func navigateBack(
        _ state: MacTeleportHistoryState,
        current: MacTeleportHistoryEntry?
    ) -> (state: MacTeleportHistoryState, target: MacTeleportHistoryEntry?) {
        guard let target = state.backStack.last else { return (state, nil) }
        var next = state
        next.backStack = Array(state.backStack.dropLast())
        if let snap = current {
            next.forwardStack = Array((state.forwardStack + [snap]).suffix(maxEntries))
        }
        return (next, target)
    }

    /// Navigate one step forward. Returns the new state and
    /// the entry to teleport to (`nil` when the forward stack
    /// is empty). Symmetric with `navigateBack`: the current
    /// location is pushed back onto the back stack.
    static func navigateForward(
        _ state: MacTeleportHistoryState,
        current: MacTeleportHistoryEntry?
    ) -> (state: MacTeleportHistoryState, target: MacTeleportHistoryEntry?) {
        guard let target = state.forwardStack.last else { return (state, nil) }
        var next = state
        if let snap = current {
            next.backStack = Array((state.backStack + [snap]).suffix(maxEntries))
        }
        next.forwardStack = Array(state.forwardStack.dropLast())
        return (next, target)
    }

    /// Build a snapshot from a region name, handle, and
    /// position — Android `currentLocationSnapshot`: unknown
    /// region or a zero handle yields `nil`; position defaults
    /// are (128, 128, 30).
    static func snapshot(
        regionName: String?,
        regionHandle: Int64,
        position: (x: Float, y: Float, z: Float)?,
        timestampMs: Int64
    ) -> MacTeleportHistoryEntry? {
        guard regionHandle != 0 else { return nil }
        let name = regionName?.trimmingCharacters(in: .whitespaces)
        return MacTeleportHistoryEntry(
            regionName: (name?.isEmpty == false) ? name! : "Region",
            regionHandle: regionHandle,
            x: position?.x ?? 128,
            y: position?.y ?? 128,
            z: position?.z ?? 30,
            timestampMs: timestampMs)
    }
}

import Foundation
import Observation

// MARK: - @Observable follow-through, batch 18 (mirror cycle 636)
//
// Queued mac parity: remaining ObservableObject stores
// (~29 after c635 batch 17). This batch migrates four
// stores end to end:
//
//   VoiceSessionAdapter
//   MacPoserSessionAdapter
//   MacObjectMediaSessionAdapter
//   MacHudSlotCoordinatorStore472
//
// Single-owner discipline: LinkpointApp owns Voice / Poser /
// ObjectMedia with @State instead of @StateObject (code
// search: no other construction site); the HUD-slot store
// has no construction site yet (per-window host is future
// work) and migrates in place. Wrapper sites become plain
// properties (session window x2, Poser + Photo Tools panes);
// no $ binding to any of the four exists.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// session/transport handles, the poser photo-settings
// mirror, and object-media caches no view reads (known
// order, applied entries, pending hook, last-fetched,
// in-flight, cooldowns). Tracked: every formerly
// @Published property, the poser account, and the
// object-media versions / appliedIds / pending tables —
// the session window's status line and counts derive from
// those tables, so ignoring them would stale the pane.
//
// Isolation kept even, not copied unevenly: Poser stays
// @MainActor (its panes and file writes already were);
// Voice / ObjectMedia / HUD keep their existing
// caller-owns-the-thread contract — adding @MainActor
// would break their nonisolated session-cycle callers.
//
// Defects fixed, not copied: equal-value setter / refresh /
// detach / reset assignments invalidated readers on every
// call (voice flow re-notes and region/disconnect resets,
// poser readout refresh and repeated errors/clears,
// object-media attach/detach and empty-table resets,
// HUD height reports and no-op overlay transitions) —
// now equality-suppressed (every value type is Equatable).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, menu-bar Voice menu,
// Settings Poser/Photo Tools panes, per-window HUD slot,
// mouse + keyboard, Escape dismissal. Sandbox and
// entitlements unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy636 {
    static let batchStores = [
        "VoiceSessionAdapter",
        "MacPoserSessionAdapter",
        "MacObjectMediaSessionAdapter",
        "MacHudSlotCoordinatorStore472",
    ]

    /// c615 audit basis (~96); 67 migrated through c635.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 67

    static var migratedAfterBatch: Int {
        migratedBeforeBatch + batchStores.count
    }

    static var remainingApprox: Int {
        auditTotalApprox - migratedAfterBatch
    }

    /// Assigning an equal tracked value still invalidates
    /// readers, so equal assignments are suppressed.
    static func maySuppressAssignment(
        newEqualsCurrent: Bool
    ) -> Bool {
        newEqualsCurrent
    }

    /// A property may be @ObservationIgnored only when no
    /// view reads it (ignored-but-UI-read = stale pane).
    static func mayIgnore(isReadByView: Bool) -> Bool {
        !isReadByView
    }
}

import Foundation
import Observation

// MARK: - @Observable follow-through, batch 13 (mirror cycle 631)
//
// Origin: Apple 63b47380 (s1325) is a test-only
// HttpResponseCap stub fix — nothing to mirror. This
// batch migrates four session adapters end to end:
//
//   MacTeleportSessionAdapter
//   MacMinimapSessionAdapter
//   MacAreaSearchSessionAdapter
//   MacInventorySessionAdapter
//
// Single-owner discipline (Appendix C.42): LinkpointApp
// owns all four with @State instead of @StateObject
// (code-search audited, no other construction site).
// Wrapper sites become plain properties (teleport
// progress panel, minimap views, session window, root
// dispatcher); area-search and inventory windows are
// @Bindable for their $adapter.sort /
// $adapter.searchQuery bindings.
//
// Ignored-but-UI-read audit: @ObservationIgnored only
// on the teleport store / auto-clear flag / re-issue
// handler, the minimap waypoint store, and the
// area-search / inventory session handles + inventory
// poll timer. Tracked: every formerly @Published
// property, plus formerly-unpublished UI-read values
// (teleport availability flags, minimap account /
// cameraYawProvider / lastFeed — regionName,
// regionHandle, radarSummary and nearbyAvatars derive
// from it — and area-search account), so no pane can
// go stale on an ignored-but-read value.
//
// Defects fixed, not copied: equal-value assignments
// invalidated readers on every poll / refresh —
// teleport snapshot/lastFailure/pendingReissue clears,
// minimap 1 s feed (isConnected/selfPosition tuple/
// party names/markers/waypoint bearing) and equal
// zoom/rings sets, area-search sort re-pick, blacklist
// refresh and detach/account clears, inventory 1 s
// poll state/statusLine/lastError. All are now
// equality-suppressed (every value type involved is
// Equatable; the self-position tuple is compared
// element-wise).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, teleport progress
// panel + menu-bar status, minimap window, area-search
// and inventory windows with keyboard search/sort,
// mouse + keyboard. Sandbox and entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy631 {
    static let batchStores = [
        "MacTeleportSessionAdapter",
        "MacMinimapSessionAdapter",
        "MacAreaSearchSessionAdapter",
        "MacInventorySessionAdapter",
    ]

    /// c615 audit basis (~96); 47 migrated through c630.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 47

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

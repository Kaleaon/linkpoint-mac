import Foundation
import Observation

// MARK: - @Observable follow-through, batch 14 (mirror cycle 632)
//
// Queued mac parity advances: remaining ObservableObject
// stores (~45 after c631 batch 13; no new landing since).
// This batch migrates four session adapters end to end:
//
//   MacAdaptiveQualitySessionAdapter
//   MacQuickPrefsSessionAdapter
//   MacViewerModeSessionAdapter
//   MacClientAoSessionAdapter
//
// Single-owner discipline (Appendix C.42): LinkpointApp
// owns quick-prefs / viewer-mode / client-AO with @State
// instead of @StateObject; the GRAPHICS settings pane
// owns adaptive-quality the same way. No other
// construction site exists for any of the four
// (code-search audited). Wrapper sites become plain
// properties (quick-prefs window, viewer-mode pane,
// client-AO pane); the session window keeps a binding
// to showOnboarding, so it is @Bindable there.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// the adaptive FPS source / controller / settings store,
// quick-prefs defaults + session handle, viewer-mode
// session handle, and client-AO seated tracker /
// session handle / controller. Tracked: every formerly
// @Published property, plus quick-prefs account and
// client-AO lastLocomotion (formerly unpublished), so
// no pane can go stale on an ignored-but-read value.
//
// Defects fixed, not copied: equal-value assignments
// invalidated readers on every feed / refresh / reset —
// adaptive FPS samples, decision reasons and manual
// re-picks, quick-prefs account/detach resets, status
// lines and equal camera rigs, viewer-mode readout
// re-reads, detach clears and repeated no-session
// errors, client-AO runtime/locomotion re-evaluates
// and sit/stand repeats. All are now
// equality-suppressed (every value type involved is
// Equatable; the camera rig is copy-compared).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, GRAPHICS settings pane,
// quick-prefs window, onboarding sheet, client-AO pane,
// mouse + keyboard. Sandbox and entitlements unchanged.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy632 {
    static let batchStores = [
        "MacAdaptiveQualitySessionAdapter",
        "MacQuickPrefsSessionAdapter",
        "MacViewerModeSessionAdapter",
        "MacClientAoSessionAdapter",
    ]

    /// c615 audit basis (~96); 51 migrated through c631.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 51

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

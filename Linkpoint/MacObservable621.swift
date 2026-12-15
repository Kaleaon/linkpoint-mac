import Foundation
import Observation

// MARK: - @Observable follow-through, batch 7 (mirror cycle 621)
//
// Origin c60fabbf..24b48f11 (Apple iOS) is a test-only
// uuidString fix — nothing to mirror. Queued mac parity
// advances instead: the remaining ObservableObject
// settings stores (~73 after c620 batch 6). This batch
// migrates four UI-read stores end to end:
//
//   MacMotionInterpolationSettingsStore
//   MacShadowDetailSettingsStore
//   MacControllerMappingsStore
//   MacAppearanceStore
//
// LinkpointApp owns shadow/appearance/remap with @State
// instead of @StateObject; panes/editor hold the store
// as a plain property. Appearance additionally moves
// from @EnvironmentObject to the @Observable environment
// (.environment(appearanceStore) at the app level,
// @Environment(MacAppearanceStore.self) in LoginView and
// SessionView) so login/session windows keep reading
// resolved/layout/settings with fine-grained tracking.
// Motion-interpolation is not instantiated yet (M3 shape);
// it migrates now so its first owner never wires the old
// wrapper. Neighbouring adapters/stores stay
// @ObservedObject/@StateObject — separate owners, later
// batches. No $store bindings exist at any site, so no
// @Bindable is needed this batch.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// defaults/directory/settingsURL/mappingsURL (never
// view-read). Tracked: settings/mappings (pane-read) and
// account in motion/appearance/remap. Defect fixed
// (c616/c618/c619/c620 class): account was not @Published
// in those three, so an account switch alone could leave
// a stale pane; account is tracked now, and
// setAccount(nil) on logout clears to defaults with no
// stale login snapshot. Appearance resolved/palette/
// layout stay computed from tracked settings.
//
// Equality suppression: all value types are Equatable,
// so update() guards equality — an equal value is
// already the loaded/persisted value or the default a
// fresh load produces, so skipping cannot lose
// persistence and no file is created early (D-U67-6).
// View onChange callbacks still fire at the binding
// site, unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// (menu bar, Cmd-comma), mouse + keyboard, resizable
// multi-window, no touch/safe-area. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

enum MacObservablePolicy621 {
    static let batchStores = [
        "MacMotionInterpolationSettingsStore",
        "MacShadowDetailSettingsStore",
        "MacControllerMappingsStore",
        "MacAppearanceStore",
    ]

    /// c615 audit basis (~96); 23 migrated through c620.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 23

    static var migratedAfterBatch: Int {
        migratedBeforeBatch + batchStores.count
    }

    static var remainingApprox: Int {
        auditTotalApprox - migratedAfterBatch
    }

    static func maySuppressUpdate(
        newEqualsCurrent: Bool,
        equalValueAlreadyPersistedOrDefault: Bool
    ) -> Bool {
        newEqualsCurrent
            && equalValueAlreadyPersistedOrDefault
    }

    /// A property may be @ObservationIgnored only when no
    /// view reads it (ignored-but-UI-read = stale pane).
    static func mayIgnore(isReadByView: Bool) -> Bool {
        !isReadByView
    }
}

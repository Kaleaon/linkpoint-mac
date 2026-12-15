import Foundation
import Observation

// MARK: - @Observable follow-through, batch 8 (mirror cycle 625)
//
// Origin 3d3e1211..87da9e78 (Apple iOS) is one test-only
// commit (s1316 SessionModalCoordinator expectations,
// 1 file +3/-4) — nothing to mirror. Queued mac parity
// advances instead: the remaining ObservableObject stores
// (~69 after c621 batch 7; c622-c624 landed gateways and
// the unpack/GridWeb contracts, not store batches). This
// batch migrates four UI-read settings stores end to end:
//
//   MacroSettingsStore
//   CameraPresetStore
//   MacGamepadMappingStore
//   MacRenderSettingsStore
//
// LinkpointApp owns gamepad/render with @State instead of
// @StateObject; panes/sheets/session screen hold the store
// as a plain property. Macro/camera owners already held
// plain properties (MacroConsoleView's per-account store,
// CameraViewModel's let store) and keep them. Neighbouring
// adapters/view models stay @ObservedObject/@StateObject —
// separate owners, later batches. No $store bindings exist
// at any site, so no @Bindable is needed this batch.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// directory/settingsURL/mappingURL/exceptionsURL (never
// view-read). Tracked: settings/mapping/exceptions
// (pane-read) and account in camera/gamepad/render —
// account was not @Published in any of the three, yet the
// render pane reads store.account for its header, so an
// account switch alone could leave a stale header; it is
// tracked now, and setAccount(nil) on logout clears to
// defaults with no stale login snapshot. Macro's account
// is an immutable per-instance let (a new store per
// account), so it cannot go stale.
//
// Equality suppression: all value types are Equatable, so
// update()/updateSettings()/updateExceptions() guard
// equality — an equal value is already the loaded/
// persisted value or the default a fresh load produces,
// so skipping cannot lose persistence and no file is
// created early (D-U67-6). View onChange callbacks still
// fire at the binding site, unchanged. Render
// saveCoreExceptionsText stays unguarded: core text is
// persisted even when it parses to the current value.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// (menu bar, Cmd-comma), mouse + keyboard, resizable
// multi-window, Application Support per-account files,
// no touch/safe-area. Sandbox/entitlements unchanged.
// UNVERIFIED-ON-APPLE (no Xcode here).

enum MacObservablePolicy625 {
    static let batchStores = [
        "MacroSettingsStore",
        "CameraPresetStore",
        "MacGamepadMappingStore",
        "MacRenderSettingsStore",
    ]

    /// c615 audit basis (~96); 27 migrated through c621.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 27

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

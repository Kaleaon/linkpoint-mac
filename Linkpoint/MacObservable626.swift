import Foundation
import Observation

// MARK: - @Observable follow-through, batch 9 (mirror cycle 626)
//
// Origin a3f3a2ff..5afa436e (Apple iOS) is one test-only
// commit (SessionModalCoordinator my-profile loadState
// expectation .loading -> .unavailable when disconnected,
// 1 file +2/-2) — nothing to mirror; mac social profile
// load states landed c613. Queued mac parity advances
// instead: remaining ObservableObject stores (~65 after
// c625 batch 8). This batch migrates four UI-read stores:
//
//   MacCmdLineStore
//   MacViewerModeStore
//   LocalRegionStore
//   MacOmnifilterStore
//
// LinkpointApp owns all four with @State instead of
// @StateObject; Settings panes / editor / onboarding /
// session screen hold them as plain properties, except
// LocalRegionSettingsView which binds $store.enabled /
// $store.shareable and therefore takes @Bindable.
// Neighbouring adapters/editor model stay
// @ObservedObject — separate owners, later batches.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// directory/settingsURL/stateURL/fileURL/defaults (never
// view-read). Tracked: settings/state/enabled/shareable/
// status/loadError (pane-read) and account in cmdline/
// viewer-mode/omnifilter — viewer-mode account was not
// @Published yet its Settings pane reads store.account
// for the header, so an account switch alone could leave
// a stale header; tracked now.
//
// Defect fixed, not copied: MacCmdLineStore and
// MacOmnifilterStore setAccount computed the new account
// directory but never assigned it (directory/file URL
// were lets), so save() and loadFileText() kept hitting
// the init account's file after a login switch. Both now
// repoint directory + file URL in setAccount, matching
// MacViewerModeStore. setAccount(nil) clears to defaults.
//
// Equality suppression: value types are Equatable, so
// update() guards equality — an equal value is already
// the loaded/persisted value or the default a fresh load
// produces, so skipping cannot lose persistence and no
// file is created early (D-U67-6). Omnifilter equal
// update still saves while loadError is set so success
// clears it. Viewer-mode saveCoreText stays unguarded:
// core text persists even when it parses to current.
// LocalRegion toggles write through didSet unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// (menu bar, Cmd-comma), resizable editor window, mouse
// + keyboard, Application Support per-account files,
// Keychain invite code untouched. Sandbox unchanged.
// UNVERIFIED-ON-APPLE (no Xcode here).

enum MacObservablePolicy626 {
    static let batchStores = [
        "MacCmdLineStore",
        "MacViewerModeStore",
        "LocalRegionStore",
        "MacOmnifilterStore",
    ]

    /// c615 audit basis (~96); 31 migrated through c625.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 31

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

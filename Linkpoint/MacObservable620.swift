import Foundation
import Observation

// MARK: - @Observable follow-through, batch 6 (mirror cycle 620)
//
// Target: design D693 Appendix C.42 state-ownership
// contract — single-owner state, derived/equal values do
// not rebuild, ignored-but-UI-read state named stale,
// busy/error observed and reset on success/logout, no
// stale login snapshot past logout. The genuine macOS
// gap is the remaining ObservableObject settings stores
// (~77 after c619 batch 5); this batch migrates four:
//
//   MacAccessibilitySettingsStore
//   MacClientAoStore
//   MacGraphicsQualitySettingsStore
//   MacLanguagePreferenceStore
//
// LinkpointApp owns all four with @State instead of
// @StateObject; panes/quick-prefs hold the store as a
// plain property. Session adapters and neighbouring
// stores (appearance, camera, remap, language adapter,
// display-power monitor, adaptive-quality adapter) stay
// @ObservedObject/@StateObject — separate owners, later
// batches.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// defaults/directory/settingsURL/preferenceURL (never
// view-read). Tracked: settings/profile/preference/
// savedPresets/lastError (pane-read) and account in all
// four. Defects fixed (c616/c618/c619 class): account
// was not @Published in any of the four, yet the
// accessibility and language panes read it — the
// language pane even keys .onChange(of: store.account)
// draft reset on it, so an account switch alone could
// leave a stale draft/pane; account is tracked now, and
// setAccount(nil) on logout clears to defaults with no
// stale login snapshot.
//
// Equality suppression: all value types are Equatable,
// so update() guards equality — an equal value is
// already the loaded/persisted value or the default a
// fresh load produces, so skipping cannot lose
// persistence and no file is created early (D-U67-6).
// Client-AO exception: an equal update still retries
// while lastError is set, so a failed save can clear
// its error on success (C.42 busy/error reset);
// setAccount also clears lastError. Graphics
// deleteSavedPreset no-ops on an absent name instead of
// rewriting presets. View onChange callbacks still
// fire at the binding site, unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// and quick-prefs (menu bar, Cmd-comma), mouse +
// keyboard, resizable multi-window, no touch/safe-area.
// Sandbox/entitlements unchanged. UNVERIFIED-ON-APPLE
// (no Xcode here).

enum MacObservablePolicy620 {
    static let batchStores = [
        "MacAccessibilitySettingsStore",
        "MacClientAoStore",
        "MacGraphicsQualitySettingsStore",
        "MacLanguagePreferenceStore",
    ]

    /// c615 audit basis (~96); 19 migrated through c619.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 19

    static var migratedAfterBatch: Int {
        migratedBeforeBatch + batchStores.count
    }

    static var remainingApprox: Int {
        auditTotalApprox - migratedAfterBatch
    }

    static func maySuppressUpdate(
        newEqualsCurrent: Bool,
        equalValueAlreadyPersistedOrDefault: Bool,
        errorPendingRetry: Bool
    ) -> Bool {
        newEqualsCurrent
            && equalValueAlreadyPersistedOrDefault
            && !errorPendingRetry
    }

    /// A property may be @ObservationIgnored only when no
    /// view reads it (ignored-but-UI-read = stale pane).
    static func mayIgnore(isReadByView: Bool) -> Bool {
        !isReadByView
    }
}

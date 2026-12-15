import Foundation
import Observation

// MARK: - @Observable follow-through, batch 5 (mirror cycle 619)
//
// Origin range Linkpoint-Apple 6b82ead2..4c632414 is one
// test-only commit (session 1307 WorldTools unpack
// test-compile fix); nothing for other shells to mirror.
// Fallback per brief: next bounded batch of remaining
// ObservableObject stores (~81 at c618, UI-read first).
// This batch: 4 Settings-window stores, each moved with
// ALL its wrapper sites in this commit (code search:
// each store appears only in its own file +
// LinkpointApp, docs aside):
//
//   MacAdaptiveOptimizationSettingsStore
//   MacWorldInputSettingsStore
//   MacPhotoSettingsStore
//   MacRecordingConsentStore
//
// LinkpointApp owns all four with @State instead of
// @StateObject; panes hold the store as a plain property.
// Session adapters in the same files
// (MacAdaptiveOptimizationSessionAdapter,
// MacPoserSessionAdapter, MacRecordingConsentAdapter)
// stay @ObservedObject — separate stores, later batches.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// defaults/directory/settingsURL/consentURL (never
// view-read). Tracked: settings/consent (pane-read) and
// account in world-input/photo/recording. Defect fixed
// (c616/c618 class): account was not @Published in those
// three, so an account switch alone never invalidated a
// pane reading it; it is tracked now.
//
// Equality suppression: all four value types are
// Equatable, so update() guards equality (adaptive
// compares after normalized()). An equal value is already
// the loaded/persisted value or the viewer default a
// fresh load produces, so skipping cannot lose
// persistence — for recording consent, an equal update
// also no longer creates the consent file early; file
// absence already means the default (D-U67-6), and a
// real flip still writes it. View onChange callbacks
// still fire at the binding site, unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// (menu bar, Cmd-comma), mouse + keyboard, resizable
// multi-window, no touch/safe-area. Sandbox/entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode here).

enum MacObservablePolicy619 {
    static let batchStores = [
        "MacAdaptiveOptimizationSettingsStore",
        "MacWorldInputSettingsStore",
        "MacPhotoSettingsStore",
        "MacRecordingConsentStore",
    ]

    /// c615 audit basis (~96); 15 migrated through c618.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 15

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

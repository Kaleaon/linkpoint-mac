import Foundation
import Observation

// MARK: - @Observable follow-through, batch 4 (mirror cycle 618)
//
// Origin range Linkpoint-Apple 66a36b7e..5d7076b1 is one
// test-only commit (VoiceParityWiringTests member rename
// .enabled -> .reconnectEnabled + initial announce
// expectation); nothing for other shells to mirror.
// Fallback per brief: next bounded batch of remaining
// ObservableObject stores (~85 at c617, UI-read first).
// This batch: 4 Settings-window stores, each moved with
// ALL its wrapper sites in this commit (MacObservable615
// mayLand rule):
//
//   MacMediaPlaybackSettingsStore  @State owner, pane plain
//   MacMovementControlStore        @State owner, pane +
//                                  quick-prefs plain;
//                                  cockpit reader was
//                                  already a plain let
//   MacGameControlSettingsStore    @State owner, pane plain
//                                  (session adapter stays
//                                  @ObservedObject)
//   MacVoiceProcessingSettingsStore @State owner, pane plain
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// defaults/directory/settingsURL (never view-read).
// Tracked: settings/style/mode (pane-read) and account
// in movement/game-control/voice. Defect fixed (c616
// class): GameControlSettingsView reads store.account
// but account was not @Published, so an account switch
// alone never invalidated the pane header; it is tracked
// now. Movement/voice account kept tracked likewise
// (identity a pane may display; setAccount reloads
// settings alongside, no stale pairing).
//
// Equality suppression: all settings types + both
// movement enums are Equatable, so update/updateStyle/
// updateMode guard equality. An equal value is already
// the loaded/persisted value (or the viewer default a
// fresh load produces), so skipping cannot lose
// persistence; view onChange callbacks still fire at
// the binding site, unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings-window panes
// (menu bar, Cmd-comma) + quick-prefs reading the same
// instance, mouse + keyboard, no touch/safe-area.
// UNVERIFIED-ON-APPLE (no Xcode in this sandbox).

enum MacObservablePolicy618 {
    static let batchStores = [
        "MacMediaPlaybackSettingsStore",
        "MacMovementControlStore",
        "MacGameControlSettingsStore",
        "MacVoiceProcessingSettingsStore",
    ]

    /// c615 audit basis (~96); c615 1 + c616 6 + c617 4
    /// migrated before this batch. Arithmetic, labelled
    /// approximate — not a fresh recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 11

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

import Foundation
import Observation

// MARK: - @Observable follow-through, batch 2 (mirror cycle 616)
//
// Continues G-615-mac-1. NOT single-pass: the c615 audit
// counted ~96 ObservableObject stores on mac; c615 migrated
// 1 (MacMemoryPressure), this cycle migrates the next
// bounded batch of 6 UI-read settings stores, leaving
// ~89 (96 - 1 - 6, same audit basis; not a fresh remote
// recount). Each store moves with ALL its wrapper sites
// in this commit (MacObservable615 mayLand rule):
//
//   HudSettingsStore              view plain; no app owner
//                                 found (pane only)
//   MacGlowSettingsStore          @State owner, view plain
//   MacAuroraSettingsStore        @State owner, view
//                                 @Bindable ($store
//                                 .forcePreview toggle)
//   DiagnosticsSettingsStore      view plain; owner is
//                                 MacDiagnosticsCenter's
//                                 plain `let settings`
//   AnimationOverrideSettingsStore @State owner, view plain
//   PoserSettingsStore            @State owner, view plain
//
// Ignored-but-UI-read audit (stale-view risk): the ONLY
// @ObservationIgnored property in each store is `defaults`
// (UserDefaults handle, never read by any view). Tracked:
// `settings` (read by every pane + LinkpointApp apply
// paths), Aurora `forcePreview` (toggle-bound, folded
// into effectiveSettings), AO/Poser `account`
// (private(set) var, kept tracked deliberately: identity
// a pane could display; setAccount always reloads
// settings alongside, so no stale pairing). Hud `account`
// is a `let` (untracked by construction, immutable).
// Computed effectiveSettings/effectiveEndpoint derive
// from tracked state, no storage.
//
// Equality suppression: every settings type here is
// Equatable, so update() guards `newValue != settings`
// (Aurora compares the normalized, force-preview-stripped
// value it would store). An equal value is by construction
// already loaded from, or already persisted to, defaults
// (or is the viewer default a fresh load would produce),
// so skipping the write cannot lose persistence; it only
// skips a spurious invalidation. View onChange callbacks
// still fire at the binding site, unchanged.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows (multi-window desktop),
// Settings-window panes (menu bar, ⌘,) reading the same
// instance, @Bindable only where a control binds directly.
// UNVERIFIED-ON-APPLE (no Xcode in this sandbox).

enum MacObservablePolicy616 {
    /// Stores migrated in this batch, in landing order.
    static let batchStores = [
        "HudSettingsStore",
        "MacGlowSettingsStore",
        "MacAuroraSettingsStore",
        "DiagnosticsSettingsStore",
        "AnimationOverrideSettingsStore",
        "PoserSettingsStore",
    ]

    /// c615 audit basis (~96 stores); arithmetic only,
    /// labelled approximate — not a fresh recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 1

    static var migratedAfterBatch: Int {
        migratedBeforeBatch + batchStores.count
    }

    static var remainingApprox: Int {
        auditTotalApprox - migratedAfterBatch
    }

    /// Equality suppression is safe only when an equal
    /// value is already the persisted/loaded value.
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

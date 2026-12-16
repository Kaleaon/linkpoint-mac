import Foundation
import Observation

// MARK: - @Observable follow-through, batch 21 (mirror cycle 641)
//
// Android 448af79a..15918e72 is a single lint-suppress commit
// (#856 Prefs.kt +2) with nothing to mirror, so this leg
// advances queued mac parity. Four window models, end to end:
//
//   CameraViewModel
//   MacroConsoleViewModel
//   MaterialEditorViewModel
//   TextModeViewModel
//
// Single-owner discipline: LinkpointApp owns all four with
// @State instead of @StateObject (app-level owners shared
// across the camera / macro / material / text-mode windows,
// the session screen and Settings — macOS multi-window
// parameters, not an iOS copy). Wrapper sites: SessionView
// plain (text-mode + camera), window views plain where they
// only read (camera, text mode) and @Bindable where they bind
// text fields (macro command/script, material object/side).
// No environment-object sites (code search at f48fc988).
//
// Ignored-but-UI-read audit: @ObservationIgnored only on the
// macro settings store (no view reads it). The session
// adapters stay TRACKED in all four models: isConnected /
// canRun derive from adapter presence, and ignoring the
// adapter would leave those gates stale on attach/detach
// whenever the accompanying tracked writes are equal-
// suppressed. The camera preset store is a let to an
// already-@Observable store, so nested settings reads track.
//
// Defects fixed, not copied: repeat-call equal assignments
// invalidated readers on every call — camera refreshFromSession
// (on appear + after every verb), macro refreshCallbacks,
// material resolveFace, text-mode refresh — now suppressed
// (every value type is Equatable). Isolation kept even:
// camera/macro stay @MainActor; material/text-mode keep
// caller-owns-the-thread as before.
//
// Sandbox and entitlements unchanged.
// UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacObservablePolicy641 {
    static let batchStores = [
        "CameraViewModel",
        "MacroConsoleViewModel",
        "MaterialEditorViewModel",
        "TextModeViewModel",
    ]

    /// c615 audit basis (~96); 79 migrated through c639.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 79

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
    /// view reads it — directly or through a computed gate
    /// like isConnected (ignored adapter = stale gate).
    static func mayIgnore(isReadByView: Bool) -> Bool {
        !isReadByView
    }

    /// A window view needs @Bindable only when it binds a
    /// model property ($model.commandLine and friends);
    /// read-only windows take the model plain.
    static func needsBindable(bindsModelProperty: Bool) -> Bool {
        bindsModelProperty
    }
}

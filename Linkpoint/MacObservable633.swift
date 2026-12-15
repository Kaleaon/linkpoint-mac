import Foundation
import Observation

// MARK: - @Observable follow-through, batch 15 (mirror cycle 633)
//
// Queued mac parity advances: remaining ObservableObject
// stores (~41 after c632 batch 14; no new origin landing).
// This batch migrates four session adapters end to end:
//
//   MacAnimationOverrideSessionAdapter
//   MacAssetStreamingAdapter
//   MacAssetUploadSessionAdapter
//   MacChatHistorySessionAdapter
//
// Single-owner discipline (Appendix C.42): LinkpointApp
// owns all four with @State instead of @StateObject; code
// search confirmed no other construction site. Wrapper
// sites become plain properties (animation-override pane,
// session window, streaming diagnostics card, upload
// studio window, chat-history window); no $ binding to
// any of the four exists.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// session handles, the upload capability map + inventory
// snapshot (read only through the tracked capability
// state / status line refresh), and chat-history
// account / archive / poll timer / list-refreshed flag.
// Tracked: every formerly @Published property, plus
// animation-override account and streaming feedAttached
// (formerly unpublished) — the AO pane's set list derives
// from account, so an account change with an already-equal
// selection previously invalidated nothing (stale pane).
//
// Defects fixed, not copied: equal-value assignments
// invalidated readers on every poll / refresh / reset —
// chat-history 1 s poll lines/sync/status, conversation
// rebuilds and selection fix-ups, AO readout re-reads,
// detach/setAccount clears and repeated errors, streaming
// snapshot/diagnostics re-notes and resets, upload
// capability refreshes and detach clears. All are now
// equality-suppressed (every value type involved is
// Equatable).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Settings pane, session
// window diagnostics card, upload studio and history
// windows, mouse + keyboard. Sandbox and entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy633 {
    static let batchStores = [
        "MacAnimationOverrideSessionAdapter",
        "MacAssetStreamingAdapter",
        "MacAssetUploadSessionAdapter",
        "MacChatHistorySessionAdapter",
    ]

    /// c615 audit basis (~96); 55 migrated through c632.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 55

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

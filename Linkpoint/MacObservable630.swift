import Foundation
import Observation

// MARK: - @Observable follow-through, batch 12 (mirror cycle 630)
//
// Queued mac parity advances: remaining ObservableObject
// stores (~53 after c628 batch 11; c629 landed no store
// migration). This batch migrates four session adapters
// end to end:
//
//   MacPresenceSessionAdapter
//   MacScriptDialogAdapter
//   MacRadarSessionAdapter
//   MacChatLogSessionAdapter
//
// Single-owner discipline (Appendix C.42): LinkpointApp
// owns presence / script-dialog / chat-log with @State
// instead of @StateObject; MacRootDispatcher owns radar
// the same way. No other construction site exists for
// any of the four (code-search audited). Wrapper sites
// become plain properties (presence views, account hub,
// quick prefs, SessionView, script-dialog sheet, radar
// dispatcher view); the chat-log window keeps a binding
// to selectedChannelKey, so it is @Bindable there.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// session handles, poll timers, the script-dialog base
// queue / first-seen stamps, chat-log account / store /
// watermark / partner-name cache, and radar stop
// distances (clamped internally, never view-read).
// Tracked: every formerly @Published property, so no
// pane can go stale on an ignored-but-read value.
//
// Defects fixed, not copied: equal-value assignments
// invalidated readers on every poll / refresh —
// presence attach/detach/status-line/lastError and
// equal settings saves, script-dialog 1 s poll
// current/queuedCount plus notification resolve/expire,
// radar history/autoPilot/reset and accept/decline of
// an absent offer, chat-log records/channels/status/
// lastError/chatLogsEnabled and equal transcript
// reloads. All are now equality-suppressed (every
// value type involved is Equatable; the tuple channel
// list is compared element-wise).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, presence / chat-log
// windows, script-dialog sheet with Escape dismissal,
// radar history menu + Auto-Pilot banner, mouse +
// keyboard. Sandbox and entitlements unchanged.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy630 {
    static let batchStores = [
        "MacPresenceSessionAdapter",
        "MacScriptDialogAdapter",
        "MacRadarSessionAdapter",
        "MacChatLogSessionAdapter",
    ]

    /// c615 audit basis (~96); 43 migrated through c628.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 43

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

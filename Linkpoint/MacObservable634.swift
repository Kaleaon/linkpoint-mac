import Foundation
import Observation

// MARK: - @Observable follow-through, batch 16 (mirror cycle 634)
//
// Origin check: Android ae14ae9f..7cfb4851 stops R8 minifying
// the release app (Joe's directive) — Android build config
// only; macOS has no minifier contract to mirror. Queued mac
// parity instead: remaining ObservableObject stores (~37
// after c633 batch 15). This batch migrates four session
// adapters end to end:
//
//   MacChatModernisationSessionAdapter
//   MacGameControlSessionAdapter
//   MacGroupChatSessionAdapter
//   MacPaymentSessionAdapter
//
// Single-owner discipline: LinkpointApp owns all four with
// @State instead of @StateObject; code search confirmed no
// other construction site. Wrapper sites become plain
// properties (game-control settings pane, Groups window +
// notice/offer cards, session window, area-search pay
// affordance, payment modal + balance window); no $ binding
// to any of the four exists.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// session handles, poll timers, controller/haptic handles,
// observers, and private caches no view reads (group-chat
// line/notice-id caches; payment next-notice-id/self-id/
// group-owned set). Tracked: every formerly @Published
// property, plus group-chat drafts + groupNames (read
// through draft(for:) / selectedGroupName) and payment
// group-name maps (read through name resolution) — ignoring
// those would stale the panes they feed.
//
// Defects fixed, not copied: equal-value assignments
// invalidated readers on every poll / refresh / reset —
// group-chat 1 s poll sessions/lines/notices/summaries/
// offers/status, game-control tick axes/buttons/amplitudes/
// gate and controller refresh, payment balance refresh and
// draft/detach clears, chat-modernisation attach/detach.
// All are now equality-suppressed (every value type
// involved is Equatable; simple enums compare by case).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, Groups/payment/game-control
// windows and panes, menu-bar status line, mouse + keyboard
// plus gamepad. Sandbox and entitlements unchanged.
// UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy634 {
    static let batchStores = [
        "MacChatModernisationSessionAdapter",
        "MacGameControlSessionAdapter",
        "MacGroupChatSessionAdapter",
        "MacPaymentSessionAdapter",
    ]

    /// c615 audit basis (~96); 59 migrated through c633.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 59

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

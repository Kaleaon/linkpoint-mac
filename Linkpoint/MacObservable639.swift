import Foundation
import Observation

// MARK: - @Observable follow-through, batch 20 (mirror cycle 639)
//
// Queued mac parity: remaining ObservableObject stores
// (~21 after c637 batch 19; c638 landed the Friends header
// policy instead). Friends live wiring (G-638M-1) is the
// larger gap — no live FriendsScreen exists yet — so this
// cycle takes the bounded batch. Four stores, end to end:
//
//   GpuTextureCache
//   MacBackgroundAssetCacheEngine
//   MacWorldInputFocusController
//   MacDiagnosticsCenter
//
// Single-owner discipline: LinkpointApp owns the texture
// cache and the diagnostics-center singleton with @State
// instead of @StateObject; the background engine stays a
// plain app-level let (no view owned it before either —
// telemetry readers now track by property access). Wrapper
// sites become plain properties (SessionView texture cache,
// Diagnostics Settings center, texture diagnostics readout).
// No $ binding or environment site for any of the four
// (code search at 042952d3).
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// queue/lock-confined internals (engine writer state,
// resident-full set), handlers/listeners, the pointer
// capture, and the diagnostics reporter/store/settings
// seams — no view reads those. Tracked: every formerly
// @Published property, plus the focus gates (see below).
//
// Defects fixed, not copied: (1) the focus gates
// (worldActive / textInputFocused / viewportFocused /
// overlayOpen / keyboardEnabled / captureDialogButtonFocused)
// were plain vars on an ObservableObject, so a view reading
// them or focusState never invalidated when they flipped —
// a stale pane; they are tracked now. (2) The background
// engine wrote telemetry on its own queue in stop() and
// runSweepInternal, bypassing publishTelemetryLocked's
// main-queue hop; every tracked write now lands on main.
// (3) Equal-value assignments invalidated readers on every
// call — per-frame refreshDiagnostics, pendingCount /
// lastFlushStatus refreshes, held-key auto-repeat inserts
// and empty clears, telemetry republishes — now suppressed
// (every value type is Equatable).
//
// Isolation kept even: texture cache and focus controller
// stay @MainActor; engine queue and diagnostics center keep
// caller-owns-the-thread (crash capture must never wait on
// main).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, menu-bar GPU menu and
// Settings (⌘,) pane readers, keyboard-focus gates for
// mouse + keyboard world input. Sandbox and entitlements
// unchanged. UNVERIFIED-ON-APPLE (no Xcode on this VM).

enum MacObservablePolicy639 {
    static let batchStores = [
        "GpuTextureCache",
        "MacBackgroundAssetCacheEngine",
        "MacWorldInputFocusController",
        "MacDiagnosticsCenter",
    ]

    /// c615 audit basis (~96); 75 migrated through c637.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 75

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

    /// A tracked write must land on the main queue when
    /// the store is not main-actor isolated (engine queue,
    /// crash-path center).
    static func trackedWriteNeedsMainHop(
        isMainActorIsolated: Bool
    ) -> Bool {
        !isMainActorIsolated
    }
}

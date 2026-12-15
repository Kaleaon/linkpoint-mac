import Foundation
import Observation

// MARK: - @Observable follow-through, batch 10 (mirror cycle 627)
//
// Origin bb359eb4..49b22629 (Apple iOS) is one commit,
// "fix(ios): optional-call syntax for forwarded URLSession
// delegate methods in boundedData collector"
// (HttpResponseCapPolicy.swift +13/-13). Verified from the
// primary source: macOS has no forwarded-delegate collector
// to fix — MacHttpByteCaps streams via URLSession
// bytes(for:) (macBoundedData) and no mac file forwards
// optional URLSession delegate methods (code search:
// "Delegate.urlSession" = 0 hits). Nothing to mirror;
// queued mac parity advances instead: remaining
// ObservableObject stores (~61 after c626 batch 9).
// This batch migrates four stores end to end:
//
//   MacSlurlDeepLinkHandler
//   MacUpdateController
//   MacAdaptiveOptimizationSessionAdapter
//   MacAgentPositionChannel465
//
// LinkpointApp owns slurl/update with @State instead of
// @StateObject; the update gate modifier and Settings pane
// hold the controller as a plain property. The SLurl sheet
// keeps binding $slurlDeepLink.pendingTeleportPrompt
// (@State + @Observable projection). Inventory view already
// held the handler as a plain optional. The adaptive
// adapter and agent-position channel have no wrapper sites
// (plain optional / plain let in the minimap adapter).
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// checker/defaults/prefs/didRunAutoCheck (update) and
// governor/sharedPool/prepWorker/predictivePreloader/
// lastPredictiveScheduleNs/store (adaptive) — none is
// view-read. Tracked: pending destinations, update state
// (isBusy derives from it), lastSnapshot/
// lastFrameDurationNanos/lastReason (statusText derives),
// position/regionMetadata and the emission counters.
//
// Defect fixed, not copied: the adaptive adapter assigned
// lastSnapshot and lastReason on every frame note, even
// when the snapshot and the "holding ..." reason were
// unchanged, invalidating status readers at frame rate.
// Both assignments are now equality-suppressed
// (BudgetSnapshot is Equatable); onDisabled likewise.
// lastFrameDurationNanos still updates per real frame.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, menu-bar Settings pane,
// main-window update alerts and SLurl sheet (Escape /
// Return), resizable minimap/map windows reading the
// position channel, mouse + keyboard. Sandbox and
// entitlements unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy627 {
    static let batchStores = [
        "MacSlurlDeepLinkHandler",
        "MacUpdateController",
        "MacAdaptiveOptimizationSessionAdapter",
        "MacAgentPositionChannel465",
    ]

    /// c615 audit basis (~96); 35 migrated through c626.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 35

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

import Foundation
import Observation

// MARK: - @Observable follow-through, batch 11 (mirror cycle 628)
//
// No new origin landing this cycle; queued mac parity
// advances: remaining ObservableObject stores (~57 after
// c627 batch 10). This batch migrates four stores end to
// end:
//
//   MacMcpBridgeLifecycleController
//   MacSwapChainSurfaceStore
//   MacRenderBackendStore
//   MacDockedSessionStore
//
// LinkpointApp owns all four with @State instead of
// @StateObject. Wrapper sites become plain properties:
// render-backend settings sections + fallback banner,
// docked floating/root/chat/placeholder views, SessionView
// (docked + render backend), MacRootDispatcher (docked).
// No $ binding sites existed for these four.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// sessionConnected/hooks/transport/watchdog/closures
// (MCP), engine/coordinators/drainWork (swap chain),
// defaults (render backend), knownFloatingIds/
// storeDismissedIds/placeholderIds/panelContent (docked;
// placeholderIds is mutated inside panelView during body,
// panelContent keeps its didSet cache-clear and was never
// @Published). Tracked where views read through computed
// paths: docked account/defaultPackKey/panelIds
// (legacyStripIds/launcher read panelIds), MCP status/
// notice/scope/relay/running/stored URLs (menu bar),
// swap-chain counts, backend/status/capability/staged
// materials.
//
// Defects fixed, not copied: swap-chain refreshCounts
// assigned both counts on every attach/detach/drain retry
// even when unchanged; MCP shutdown/updateRelayState/
// scope/URL applies and docked chatMode/strip/floatingIds
// assigned equal values unconditionally; render-backend
// setBackend/refreshProbe/updateStatus likewise, and its
// staged-materials struct was mutated in place (attach/
// reset/destroy notify even on a no-op). All are now
// equality-suppressed / copy-compared (every value type
// involved is Equatable).
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, menu-bar MCP surface,
// Settings GRAPHICS tab, docked multi-window panels with
// floating WindowGroup, mouse + keyboard. Sandbox and
// entitlements unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy628 {
    static let batchStores = [
        "MacMcpBridgeLifecycleController",
        "MacSwapChainSurfaceStore",
        "MacRenderBackendStore",
        "MacDockedSessionStore",
    ]

    /// c615 audit basis (~96); 39 migrated through c627.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 39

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

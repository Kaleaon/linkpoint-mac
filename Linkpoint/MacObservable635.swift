import Foundation
import Observation

// MARK: - @Observable follow-through, batch 17 (mirror cycle 635)
//
// Origin check: Android 7cfb4851..8003e9d5 is CI only
// (managed-device testedAbi + stop caching the GMD system
// image; .github action + build.gradle.kts) — no mac
// contract. Queued mac parity instead: remaining
// ObservableObject stores (~33 after c634 batch 16). This
// batch migrates four adapters end to end:
//
//   MacMeshLodAdapter
//   MacRenderModeSessionAdapter
//   MacWaterPrimSessionAdapter
//   MacMediaPlaybackSessionAdapter
//
// Single-owner discipline: LinkpointApp owns MeshLod /
// RenderMode / MediaPlayback with @State instead of
// @StateObject (code search: no other construction site);
// WaterPrim stays owned by MacViewerSession as a plain let
// (per-session, not per-window). Wrapper sites become plain
// properties (session window x3, render-mode pane, mesh-LOD
// diagnostics view); no $ binding to any of the four exists.
//
// Ignored-but-UI-read audit: @ObservationIgnored only on
// session/transport/producer handles, private caches and
// registries no view reads (LOD signatures, render notice
// state, media impls/queue/in-flight, water-prim plans /
// displacers / environment map / mesh supply), and the LOD
// mesh fetcher (views read diagnostics.fetcherWired, which
// stays tracked). Tracked: every formerly @Published
// property.
//
// Defects fixed, not copied: equal-value refresh / detach /
// reset assignments invalidated readers on every call
// (render-mode readout refresh + detach clears, media
// attach/detach clears and repeated navigate notes/errors,
// LOD diagnostics refresh on forget/reset) — now
// equality-suppressed. Water-prim planVersion bumps are
// genuine changes and stay unsuppressed.
//
// macOS parameters, not an iOS copy: app-level @State
// owners shared across windows, session/render panes and
// menu-bar GPU readout, per-session water-prim cache shared
// by every world-view window, mouse + keyboard. Sandbox and
// entitlements unchanged. UNVERIFIED-ON-APPLE (no Xcode).

enum MacObservablePolicy635 {
    static let batchStores = [
        "MacMeshLodAdapter",
        "MacRenderModeSessionAdapter",
        "MacWaterPrimSessionAdapter",
        "MacMediaPlaybackSessionAdapter",
    ]

    /// c615 audit basis (~96); 63 migrated through c634.
    /// Arithmetic, labelled approximate — not a recount.
    static let auditTotalApprox = 96
    static let migratedBeforeBatch = 63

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

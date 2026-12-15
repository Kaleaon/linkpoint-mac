import Foundation

// Mirror cycle 635 test vectors: @Observable batch 17
// (4 adapters). No network, no session attach: every
// adapter is exercised detached — resets, repeated clears
// and no-session verbs only.

@MainActor
enum MacObservable635TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy635.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy635.migratedAfterBatch == 67)
        check("remaining-approx",
            MacObservablePolicy635.remainingApprox == 29)
        check("suppress-equal",
            MacObservablePolicy635.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy635.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy635.mayIgnore(
                isReadByView: true))

        // Mesh LOD: detached, diagnostics honest-empty,
        // repeated reset holds the empty readout.
        let lod = MacMeshLodAdapter()
        check("lod-detached",
            lod.trackedObjectCount == 0
                && lod.diagnostics.trackedObjectCount == 0
                && !lod.diagnostics.fetcherWired)
        lod.reset()
        lod.reset()
        check("lod-repeat-reset",
            lod.diagnostics == MacMeshLodDiagnostics(
                lodFactor: lod.lodFactor))

        // Render mode: no session, readout nil/zero (never
        // a measured report), repeated detach/refresh and
        // a repeated detached apply hold state.
        let render = MacRenderModeSessionAdapter()
        check("render-detached",
            !render.isConnected
                && render.currentSettings == nil
                && render.regionReport == nil
                && render.overLimitCount == 0
                && render.lastError == nil)
        render.refreshReadout()
        render.detach()
        render.resetOnDisconnected()
        check("render-repeat-detach",
            !render.isConnected
                && render.currentSettings == nil
                && render.overLimitCount == 0)

        // Water prim: per-session cache starts empty;
        // clear bumps the version clock (genuine change)
        // and invents no plans or markers.
        let water = MacWaterPrimSessionAdapter()
        check("water-empty",
            water.planVersion == 0
                && water.plans.isEmpty
                && water.markedCount == 0)
        water.clear()
        water.clear()
        check("water-repeat-clear",
            water.planVersion == 2
                && water.plans.isEmpty
                && water.markedCount == 0)

        // Media playback: detached, status line says so,
        // repeated detach/region reset track no impls.
        let media = MacMediaPlaybackSessionAdapter()
        check("media-detached",
            !media.isConnected
                && media.lastError == nil
                && media.lastNote == nil
                && media.implCount == 0
                && media.statusLine.contains("no session"))
        media.detach()
        media.resetOnDisconnected()
        media.resetOnRegionChange()
        check("media-repeat-detach",
            !media.isConnected
                && media.implCount == 0
                && media.queuedFrameCount == 0)
        return failures
    }
}

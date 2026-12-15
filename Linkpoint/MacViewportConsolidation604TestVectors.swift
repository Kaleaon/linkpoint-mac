// Golden checks for mirror cycle 604 (Linkpoint-Apple PR #208
// merge 887d1fcf viewport consolidation, macOS parameters).
// Pure data + self-check; mirrored by the python replica run at
// landing time. UNVERIFIED-ON-APPLE.

import Foundation

enum MacViewportConsolidation604TestVectors {
    static func failures() -> [String] {
        var failed: [String] = []
        func check(_ ok: Bool, _ name: String) {
            if !ok { failed.append(name) }
        }
        typealias P = MacViewportConsolidation604
        func obj(
            _ id: Int64, hud: Bool = false,
            dist: Double, radius: Double
        ) -> P.SceneObjectRef {
            P.SceneObjectRef(
                localId: id, fullId: nil, isHud: hud,
                distanceMeters: dist, radiusMeters: radius)
        }

        // Single shell: second attach returns existing engine;
        // another window gets its own.
        var registry = P.EngineRegistry()
        let first = registry.attach(windowId: 1)
        check(registry.attach(windowId: 1) == first,
              "second-attach-returns-existing")
        check(registry.attach(windowId: 2) != first,
              "second-window-own-engine")

        // Live settings apply in place, clamped, no recreation.
        var snap = P.GraphicsSettings()
        snap.ssaoQuality = .high
        snap.ssrEnabled = true
        snap.antiAliasingMode = .msaa4x
        snap.glowOn = true
        snap.shadowDetail = -3
        snap.drawDistanceMeters = .nan
        check(registry.applyGraphicsSettings(windowId: 1, snap),
              "apply-live-settings")
        let engine = registry.engine(windowId: 1)
        check(engine?.engineId == first, "apply-keeps-engine-id")
        check(engine?.settings.ssaoQuality == .high
              && engine?.settings.ssrEnabled == true
              && engine?.settings.antiAliasingMode == .msaa4x
              && engine?.settings.glowOn == true,
              "apply-settings-values")
        check(engine?.settings.shadowDetail == 0
              && engine?.settings.shadowingEnabled == false,
              "shadow-detail-clamped")
        check(engine?.settings.drawDistanceMeters == 192,
              "nan-draw-distance-keeps-previous")
        check(registry.engine(windowId: 2)?.settings.ssaoQuality
              == .medium, "other-window-settings-untouched")

        // Torn-down window refuses apply whole.
        registry.teardown(windowId: 1)
        check(!registry.applyGraphicsSettings(windowId: 1, snap),
              "apply-after-teardown-refused")
        check(registry.engine(windowId: 1) == nil,
              "teardown-removes-engine")

        // Version-gated ingest + kill reconciliation + reset.
        var tracker = P.SceneIngestTracker()
        let sceneA = [obj(1001, dist: 2, radius: 2),
                      obj(1002, dist: 92, radius: 0.5),
                      obj(1003, hud: true, dist: 0, radius: 0.25)]
        check(tracker.ingest(version: 7, objects: sceneA)
              == .applied(killedLocalIds: []), "ingest-first")
        check(tracker.ingest(version: 7, objects: [])
              == .skippedSameVersion, "ingest-same-version-skipped")
        check(tracker.ingest(
                version: 8,
                objects: [obj(1001, dist: 2, radius: 2),
                          obj(1003, hud: true, dist: 0, radius: 0.25)])
              == .applied(killedLocalIds: [1002]), "ingest-kill-diff")
        tracker.reset()
        check(tracker.ingest(version: 8, objects: sceneA)
              == .applied(killedLocalIds: []),
              "reset-reingests-same-version")

        // Histogram: nil gate, HUD/beyond excluded, at-limit in.
        check(P.lodHistogram(
                objects: [], hasDiagnostics: false,
                drawDistanceMeters: 192, lodFactor: 1) == nil,
              "histogram-nil-before-scene")
        check(P.lodHistogram(
                objects: [], hasDiagnostics: true,
                drawDistanceMeters: 192, lodFactor: 1)?.total == 0,
              "histogram-diagnostics-only-zero")
        let counts = P.lodHistogram(
            objects: sceneA + [obj(1004, dist: 192, radius: 0.5),
                               obj(1005, dist: 193, radius: 0.5),
                               obj(1006, dist: .nan, radius: 1)],
            hasDiagnostics: false,
            drawDistanceMeters: 192, lodFactor: 1)
        check(counts?.high == 1, "histogram-near-high")
        check(counts?.lowest == 2, "histogram-far-and-at-limit-lowest")
        check(counts?.total == 3, "histogram-hud-beyond-excluded")
        check(counts?.excludedNonFinite == 1,
              "histogram-nan-excluded-not-bucketed")

        // One floored factor feeds histogram and readout alike.
        let floored = P.selectedReadout(
            object: obj(2001, dist: 10, radius: 30), lodFactor: 0)
        check(floored.lodFactor == MacMeshLod.minimumLodFactor,
              "readout-factor-floored")
        check(abs((floored.tan ?? -1) - 0.03) < 0.000001
              && floored.detail == 0,
              "readout-tan-and-detail")
        check(P.selectedReadout(
                object: obj(2002, dist: 0, radius: 1),
                lodFactor: 1).tan == nil,
              "readout-zero-distance-tan-nil")
        return failed
    }
}

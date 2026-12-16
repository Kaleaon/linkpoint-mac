import Foundation

// Mirror cycle 640 test vectors: Android #856 render-
// attempt crash recovery + staged-optional non-fatal
// failure, in macOS parameters (one Metal backend,
// degraded-profile recovery instead of a backend switch).
// Store checks use an isolated UserDefaults suite; the
// Metal probe reads the real device, so degraded checks
// pin fallbackOccurred/banner, never a specific label.

@MainActor
enum MacRenderAttempt640TestVectors {
    private struct PrepareError: Error {}

    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }

        // Marker encode/decode (Android
        // RenderAttemptRecoveryTest goldens, translated).
        let marker = MacRenderBackendProbe
            .encodeRenderAttemptMarker()
        check("marker-encode", marker == "metal:metal")
        let detail = MacRenderBackendProbe
            .interruptedRenderAttemptDetail(
                marker: marker, persistedBackend: .metal)
        check("interrupted-recovers",
            detail?.contains("Metal") == true)
        check("no-marker-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: nil, persistedBackend: .metal)
                == nil)
        check("empty-marker-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: "", persistedBackend: .metal)
                == nil)
        check("garbage-marker-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: "garbage",
                    persistedBackend: .metal) == nil)
        // Unknown tokens must not fail open into recovery.
        check("unknown-backend-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: "opengl_es:metal",
                    persistedBackend: .metal) == nil)
        check("unknown-api-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: "metal:vulkan",
                    persistedBackend: .metal) == nil)
        check("extra-token-nil",
            MacRenderBackendProbe
                .interruptedRenderAttemptDetail(
                    marker: "metal:metal:extra",
                    persistedBackend: .metal) == nil)

        // Interrupted fallback status: degraded, banner up,
        // still Metal (D177-1/D177-2).
        let status = MacRenderBackendProbe
            .buildInterruptedAttemptFallback(
                requested: .metal, capability: .none,
                detail: detail ?? "")
        check("fallback-degraded", status.fallbackOccurred)
        check("fallback-banner", status.showFallbackBanner)
        check("fallback-stays-metal",
            status.activeBackend == .metal
                && status.engineLabel == "Metal (degraded)")
        check("fallback-names-retry",
            status.fallbackReason?.contains("Re-select")
                == true)

        // Store lifecycle on an isolated suite: leftover
        // marker -> degraded launch, marker consumed once;
        // begin/complete round-trip; re-select retries.
        let suite = "MacRenderAttempt640TestVectors"
        if let defaults = UserDefaults(suiteName: suite) {
            defaults.removePersistentDomain(forName: suite)
            defaults.set(marker,
                forKey: MacRenderBackendStore
                    .renderAttemptMarkerKey)
            let recovered = MacRenderBackendStore(
                defaults: defaults)
            check("store-recovers-degraded",
                recovered.status.fallbackOccurred
                    && recovered.interruptedAttemptDetail
                        != nil)
            check("store-consumes-marker",
                defaults.object(
                    forKey: MacRenderBackendStore
                        .renderAttemptMarkerKey) == nil)
            recovered.setBackend(.metal)
            check("reselect-clears-detail",
                recovered.interruptedAttemptDetail == nil)
            recovered.beginRenderAttempt()
            check("begin-writes-marker",
                defaults.string(
                    forKey: MacRenderBackendStore
                        .renderAttemptMarkerKey) == marker)
            recovered.completeRenderAttempt()
            check("complete-clears-marker",
                defaults.object(
                    forKey: MacRenderBackendStore
                        .renderAttemptMarkerKey) == nil)
            // Clean launch: no interrupted detail.
            let clean = MacRenderBackendStore(
                defaults: defaults)
            check("clean-launch-no-detail",
                clean.interruptedAttemptDetail == nil)
            defaults.removePersistentDomain(forName: suite)
        } else {
            failures.append("suite-unavailable")
        }

        // Staged optional failure is non-fatal (Android
        // optionalMaterialFailureDoesNotAbortStaging):
        // engine published before staging, broken optional
        // skipped + reported, good one attached + warmed.
        var published: [String] = []
        var warmed: [String] = []
        var reported: [String] = []
        let result = MacStagedOptionalRunner640
            .initializeAndStageOptional(
                needsCorePreload: false,
                optionalNames: ["broken", "good"],
                preloadCore: { [:] },
                createEngine: { _ in "engine" },
                onEngineReady: { published.append($0) },
                shouldStageOptional: { _ in true },
                prepareOptional: { name in
                    if name == "broken" {
                        throw PrepareError()
                    }
                    return MacPreparedMaterialPayload471(
                        name: name, byteCount: 1,
                        elapsedMs: 0, source: .compiled)
                },
                attachOptional: { _, _, _ in true },
                warmOptionalVariant: { _, name in
                    warmed.append(name)
                },
                onOptionalFailure: { name, _ in
                    reported.append(name)
                })
        check("staged-engine-published",
            result.engine == "engine"
                && published == ["engine"])
        check("staged-failure-recorded",
            result.outcome.failures == ["broken"]
                && reported == ["broken"])
        check("staged-good-attached",
            result.outcome.attached == ["good"]
                && warmed == ["good"])

        // shouldStageOptional false: nothing staged, no
        // failure accounting.
        let skipped = MacStagedOptionalRunner640
            .stageOptional(
                engine: "engine",
                optionalNames: ["broken"],
                shouldStageOptional: { _ in false },
                prepareOptional: { _ in
                    throw PrepareError()
                },
                attachOptional: { _, _, _ in true })
        check("staged-skipped-clean",
            skipped.attached.isEmpty
                && skipped.failures.isEmpty)

        // Attach returning false: not attached, not a
        // prepare failure.
        let refused = MacStagedOptionalRunner640
            .stageOptional(
                engine: "engine",
                optionalNames: ["good"],
                shouldStageOptional: { _ in true },
                prepareOptional: { name in
                    MacPreparedMaterialPayload471(
                        name: name, byteCount: 1,
                        elapsedMs: 0, source: .compiled)
                },
                attachOptional: { _, _, _ in false })
        check("staged-attach-refused",
            refused.attached.isEmpty
                && refused.failures.isEmpty)
        return failures
    }
}

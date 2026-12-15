import Foundation

// Mirror cycle 627 test vectors: @Observable batch 10
// (4 stores). No network: the update controller is only
// dismissed (idle no-op) against an isolated defaults
// suite; the adaptive adapter runs on an isolated-suite
// settings store; suites are removed after.

@MainActor
enum MacObservable627TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy627.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy627.migratedAfterBatch == 39)
        check("remaining-approx",
            MacObservablePolicy627.remainingApprox == 57)
        check("suppress-equal",
            MacObservablePolicy627.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy627.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy627.mayIgnore(
                isReadByView: true))

        // SLurl handler: starts empty, non-SLurl rejected,
        // dismiss/consume/take on empty are safe no-ops.
        let slurl = MacSlurlDeepLinkHandler()
        check("slurl-empty",
            slurl.pendingLoginDestination == nil
                && slurl.pendingTeleportPrompt == nil)
        check("slurl-rejects-plain",
            !slurl.handleExternalSlurl(
                "not a url", isConnected: false)
                && slurl.pendingLoginDestination == nil)
        slurl.dismissPendingTeleport()
        slurl.consumePendingLoginDestination()
        check("slurl-take-empty",
            slurl.takePendingTeleport() == nil)

        // Update controller: idle, not busy, dismiss is a
        // no-op from idle. No checkAuto (network).
        let suite = "linkpoint.vectors627"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let update = MacUpdateController(defaults: defaults)
        check("update-idle",
            update.state == .idle && !update.isBusy)
        update.dismiss()
        check("update-dismiss-idle", update.state == .idle)

        // Adaptive adapter: no frame yet, one real frame
        // note records duration + reason, disable resets.
        let store = MacAdaptiveOptimizationSettingsStore(
            defaults: defaults)
        let adapter =
            MacAdaptiveOptimizationSessionAdapter(store: store)
        check("adaptive-no-frame",
            adapter.lastFrameDurationNanos == nil
                && adapter.lastReason == "no frame yet")
        let snap = adapter.noteFrameDurationNanos(16_666_667)
        check("adaptive-frame",
            adapter.lastFrameDurationNanos == 16_666_667
                && adapter.lastSnapshot == snap
                && adapter.lastReason != "no frame yet")
        adapter.onDisabled()
        check("adaptive-disabled",
            adapter.lastReason
                == "disabled — governor reset to Full")
        defaults.removePersistentDomain(forName: suite)

        // Agent position channel: dedup + counters.
        let channel = MacAgentPositionChannel465()
        check("agent-empty",
            channel.position == nil
                && channel.positionEmissions == 0)
        check("agent-apply",
            channel.apply(
                source: .agentMovementComplete,
                components: [128, 64, 25])
                && channel.positionEmissions == 1)
        check("agent-dedup",
            !channel.apply(
                source: .agentMovementComplete,
                components: [128, 64, 25])
                && channel.positionEmissions == 1)
        channel.resetForTeardown()
        check("agent-reset",
            channel.position == nil
                && channel.positionEmissions == 2)
        return failures
    }
}

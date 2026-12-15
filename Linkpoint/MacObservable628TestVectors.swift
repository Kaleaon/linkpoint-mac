import Foundation

// Mirror cycle 628 test vectors: @Observable batch 11
// (4 stores). No network, no transport start: the MCP
// controller is only stopped from idle, the swap-chain
// store never attaches a window, the render-backend store
// uses an isolated defaults suite, the docked store loads
// defaults for no account.

@MainActor
enum MacObservable628TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy628.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy628.migratedAfterBatch == 43)
        check("remaining-approx",
            MacObservablePolicy628.remainingApprox == 53)
        check("suppress-equal",
            MacObservablePolicy628.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy628.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy628.mayIgnore(
                isReadByView: true))

        // MCP controller: idle stop is a safe no-op, relay
        // feed + scope select round-trip.
        let mcp = MacMcpBridgeLifecycleController(
            setEnabledPref: { _ in })
        check("mcp-stopped",
            mcp.status == .stopped && !mcp.isRunning)
        mcp.stop()
        check("mcp-stop-idle",
            mcp.status == .stopped && mcp.notice == nil
                && mcp.runningInfo == nil)
        mcp.updateRelayState(MacMcpRelayConnectionState())
        check("mcp-relay-default",
            mcp.relayState == MacMcpRelayConnectionState())
        mcp.triggerKillSwitch()
        check("mcp-kill-notice", mcp.notice != nil)
        mcp.stop()
        check("mcp-notice-cleared", mcp.notice == nil)

        // Swap-chain store: counts start at zero, unknown
        // detach + termination are safe.
        let swap = MacSwapChainSurfaceStore()
        check("swap-zero",
            swap.pendingDestroyCount == 0
                && swap.attachedWindowCount == 0)
        swap.windowSurfaceDetached(windowKey: "none")
        swap.handleAppTermination()
        check("swap-still-zero",
            swap.pendingDestroyCount == 0
                && swap.attachedWindowCount == 0)

        // Render-backend store: isolated defaults, equal
        // status update + dismiss are safe.
        let suite = "linkpoint.vectors628"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let backend = MacRenderBackendStore(defaults: defaults)
        let statusBefore = backend.status
        backend.updateStatus(statusBefore)
        check("backend-status-stable",
            backend.status == statusBefore)
        backend.setBackend(backend.backend)
        check("backend-stable",
            backend.status == statusBefore)
        backend.destroyStagedOptionalMaterials()
        backend.destroyStagedOptionalMaterials()
        check("backend-staged-destroyed",
            backend.stagedOptionalMaterials.destroyed)
        defaults.removePersistentDomain(forName: suite)

        // Docked store: defaults load, Zen round-trips,
        // chat mode + dispose are safe.
        let docked = MacDockedSessionStore()
        check("docked-no-account", docked.account == nil)
        check("docked-no-floating",
            docked.floatingIds.isEmpty
                && docked.floatingCount() == 0)
        let zenBefore = docked.state.zen
        docked.toggleZen()
        docked.toggleZen()
        check("docked-zen-roundtrip",
            docked.state.zen == zenBefore)
        docked.showChatMode(.local)
        check("docked-chat-local", docked.chatMode == .local)
        docked.disposeFloatingWindows()
        check("docked-disposed",
            docked.floatingIds.isEmpty
                && docked.selectedLegacyPanelId == nil)
        return failures
    }
}

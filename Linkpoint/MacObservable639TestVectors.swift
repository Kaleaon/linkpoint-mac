import Foundation

// Mirror cycle 639 test vectors: @Observable batch 20
// (4 stores). No network, no session attach: the texture
// cache and focus controller are exercised detached. The
// background engine and diagnostics center are not
// constructed here — one owns disk-cache hooks, the other
// restores a report queue from disk; their migration is
// pinned by the policy checks + wrapper grep.

@MainActor
enum MacObservable639TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy639.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy639.migratedAfterBatch == 79)
        check("remaining-approx",
            MacObservablePolicy639.remainingApprox == 17)
        check("suppress-equal",
            MacObservablePolicy639.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy639.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy639.mayIgnore(
                isReadByView: true))
        check("main-hop-off-main-store",
            MacObservablePolicy639.trackedWriteNeedsMainHop(
                isMainActorIsolated: false))
        check("no-hop-main-actor-store",
            !MacObservablePolicy639.trackedWriteNeedsMainHop(
                isMainActorIsolated: true))

        // Texture cache: admit/note/frame keep diagnostics
        // honest; repeat frames with no change are stable.
        let cache = GpuTextureCache(budgetBytes: 1_000_000)
        check("cache-empty",
            cache.diagnostics.textureCount == 0)
        let id = UUID()
        cache.admit(id: id, bytes: 4096, width: 256)
        check("cache-admitted",
            cache.diagnostics.textureCount == 1
                && cache.diagnostics.textureBytesUsed == 4096
                && cache.projectionTextureWidth(for: id) == 256)
        cache.noteUsed(id)
        cache.beginFrame()
        let settled = cache.diagnostics
        cache.beginFrame()
        check("cache-stable-diagnostics",
            cache.diagnostics == settled)
        cache.reset()
        check("cache-reset",
            cache.diagnostics.textureCount == 0
                && cache.projectionTextureWidth(for: id) == nil)

        // Focus controller: gates fold into focusState,
        // clearing held keys is repeatable, viewport starts
        // unfocused (trap T7).
        let focus = MacWorldInputFocusController()
        check("focus-starts-unfocused",
            !focus.viewportFocused && focus.heldKeys.isEmpty)
        focus.viewportFocused = true
        check("focus-state-tracks-gates",
            focus.focusState.viewportFocused
                && focus.focusState.worldActive
                && focus.focusState.keyboardEnabled)
        focus.overlayOpen = true
        check("focus-overlay-gate",
            focus.focusState.overlayOpen)
        focus.clearHeld()
        focus.clearHeld()
        check("focus-repeat-clear",
            focus.heldKeys.isEmpty)
        return failures
    }
}

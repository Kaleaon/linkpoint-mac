import Foundation

// Mirror cycle 624 test vectors: unpack verify deadline
// wiring (configured deadline honoured, not hardcoded
// 8000) and per-grid web-store registry (corrected
// orphan-reconcile contract, multi-window deferral).
// Pure checks; no sockets, no windows, no WebKit.

enum MacUnpackGridWeb624TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        typealias Registry = MacGridWebStoreRegistry624

        // MARK: Unpack deadline wiring

        check("default-deadline-8000",
            MacUnpackTimingConfig624.default.verifyDeadlineMs
                == MacSafeUnpackPolicy.verifyTimeoutMs)
        var def = MacUnpackVerificationTracker624(expectedCount: 3)
        check("default-tracker-deadline",
            def.deadlineMs == 8_000)
        check("default-waits-before-deadline",
            def.tick(elapsedMs: 7_999, arrived: 0) == .keepWaiting)
        check("default-stops-at-deadline",
            def.tick(elapsedMs: 8_000, arrived: 0)
                == .stop(confirmed: 0))

        // The iOS bug: a configured shorter deadline was
        // ignored for the hardcoded 8000.
        var fast = MacUnpackVerificationTracker624(
            expectedCount: 3,
            timing: MacUnpackTimingConfig624(verifyDeadlineMs: 500))
        check("fast-deadline-from-config", fast.deadlineMs == 500)
        check("fast-waits-before-500",
            fast.tick(elapsedMs: 499, arrived: 1) == .keepWaiting)
        check("fast-stops-at-500-not-8000",
            fast.tick(elapsedMs: 500, arrived: 1)
                == .stop(confirmed: 1))

        // And a longer configured deadline must not be
        // cut short at 8000.
        var slow = MacUnpackVerificationTracker624(
            expectedCount: 3,
            timing: MacUnpackTimingConfig624(
                verifyDeadlineMs: 20_000))
        check("slow-still-waiting-at-8000",
            slow.tick(elapsedMs: 8_000, arrived: 0) == .keepWaiting)
        check("slow-stops-at-20000",
            slow.tick(elapsedMs: 20_000, arrived: 2)
                == .stop(confirmed: 2))

        var done = MacUnpackVerificationTracker624(
            expectedCount: 2,
            timing: MacUnpackTimingConfig624(verifyDeadlineMs: 500))
        check("all-arrived-stops-early",
            done.tick(elapsedMs: 100, arrived: 2)
                == .stop(confirmed: 2))

        var stable = MacUnpackVerificationTracker624(
            expectedCount: 5,
            timing: MacUnpackTimingConfig624(
                verifyDeadlineMs: 60_000,
                stableTicksRequired: 3))
        _ = stable.tick(elapsedMs: 250, arrived: 2)
        _ = stable.tick(elapsedMs: 500, arrived: 2)
        _ = stable.tick(elapsedMs: 750, arrived: 2)
        check("stable-ticks-stop",
            stable.tick(elapsedMs: 1_000, arrived: 2)
                == .stop(confirmed: 2))

        // MARK: Grid web-store registry

        check("normalize-blank-default",
            Registry.normalize("  ") == "default")
        check("normalize-mock-local",
            Registry.normalize("Mock") == "local")
        check("profile-name",
            Registry.profileName(forGridKey: "Agni") == "grid_agni")

        var reg = Registry(
            mode: .identifiedPersistent,
            knownGridKeys: ["agni", "osgrid", "kitely"])
        // Corrected contract: known + non-live + present
        // deletes with no pendingDelete ever set (the
        // exact case that returned [] on iOS).
        let reconciled = reg.reconcileOrphans(
            discoveredProfileNames: ["grid_agni", "grid_foreign"])
        check("orphan-known-present-deleted",
            reconciled == [.deleteStore(gridKey: "agni")])
        check("orphan-removed-from-known",
            !reg.knownGridKeys.contains("agni"))
        check("orphan-absent-stays-known",
            reg.knownGridKeys.contains("osgrid"))
        check("orphan-foreign-untouched",
            reg.knownGridKeys == ["osgrid", "kitely"])

        // Live grid is never reconciled away.
        _ = reg.attach(windowId: "w1", gridKey: "osgrid")
        _ = reg.attach(windowId: "w2", gridKey: "osgrid")
        check("live-grid-not-reconciled",
            reg.reconcileOrphans(
                discoveredProfileNames: ["grid_osgrid"]).isEmpty)
        check("two-windows-one-grid",
            reg.liveWindowCount(forGridKey: "osgrid") == 2)

        // Clear with live windows defers until last close.
        check("clear-live-defers",
            reg.clearGrid("osgrid")
                == [.clearData(gridKey: "osgrid"),
                    .deferDelete(gridKey: "osgrid")])
        check("detach-not-last-no-delete",
            reg.detach(windowId: "w1").isEmpty)
        check("detach-last-deletes",
            reg.detach(windowId: "w2")
                == [.deleteStore(gridKey: "osgrid")])

        // Attach cancels a deferred deletion.
        _ = reg.attach(windowId: "w3", gridKey: "kitely")
        _ = reg.clearGrid("kitely")
        _ = reg.attach(windowId: "w4", gridKey: "kitely")
        check("attach-cancels-pending-delete",
            reg.pendingDelete.isEmpty)
        _ = reg.detach(windowId: "w3")
        check("cancelled-delete-not-completed",
            reg.detach(windowId: "w4").isEmpty)

        // Account creation is always ephemeral.
        var reg2 = Registry(mode: .identifiedPersistent)
        check("account-creation-ephemeral",
            reg2.attach(windowId: "join", gridKey: "agni",
                        purpose: .accountCreation)
                == [.bindNonPersistent(
                    windowId: "join", gridKey: "agni")])
        check("account-creation-not-known",
            reg2.knownGridKeys.isEmpty)
        check("bind-failed-downgrades",
            reg2.bindFailed(windowId: "join")
                == [.bindNonPersistent(
                    windowId: "join", gridKey: "agni")]
                && reg2.mode == .ephemeralFallback)
        check("ephemeral-reconcile-noop",
            reg2.reconcileOrphans(
                discoveredProfileNames: ["grid_agni"]).isEmpty)
        check("ephemeral-clear-menu-disabled",
            !reg2.mayClearWebsiteData(forGridKey: "agni"))

        // Termination flushes live grids only, sorted.
        var reg3 = Registry(mode: .identifiedPersistent)
        _ = reg3.attach(windowId: "a", gridKey: "osgrid")
        _ = reg3.attach(windowId: "b", gridKey: "agni")
        _ = reg3.attach(windowId: "c", gridKey: "agni")
        check("terminate-flushes-live-grids",
            reg3.applicationWillTerminate()
                == [.flushCookies(gridKey: "agni"),
                    .flushCookies(gridKey: "osgrid")])
        check("clear-menu-enabled-known",
            reg3.mayClearWebsiteData(forGridKey: "agni"))
        check("clear-menu-disabled-unknown",
            !reg3.mayClearWebsiteData(forGridKey: "kitely"))

        return failures
    }
}

import Foundation

// Mirror cycle 626 test vectors: @Observable batch 9
// (4 stores). Signed-out stores write nothing; account
// switches only repoint directories (no update while an
// account is set, so no file is created); LocalRegion
// uses an isolated defaults suite, removed after.

@MainActor
enum MacObservable626TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy626.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy626.migratedAfterBatch == 35)
        check("remaining-approx",
            MacObservablePolicy626.remainingApprox == 61)
        check("suppress-equal-persisted",
            MacObservablePolicy626.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy626.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("never-ignore-ui-read",
            !MacObservablePolicy626.mayIgnore(
                isReadByView: true))

        // CmdLine: signed out, equal no-op, toggle in
        // memory only, reset, directory repoints with
        // account (the c626 defect fix).
        let cmd = MacCmdLineStore()
        check("cmd-no-account", cmd.account == nil)
        check("cmd-defaults",
            cmd.settings == .viewerDefaults)
        cmd.update(cmd.settings)
        check("cmd-equal-noop",
            cmd.settings == .viewerDefaults)
        var cmdNext = cmd.settings
        cmdNext.enabled = false
        cmd.update(cmdNext)
        check("cmd-change", cmd.settings == cmdNext)
        cmd.resetToViewerDefaults()
        check("cmd-reset",
            cmd.settings == .viewerDefaults)
        let cmdDirBefore = cmd.directory
        cmd.setAccount("Vectors 626")
        check("cmd-account",
            cmd.account == "Vectors 626")
        check("cmd-directory-repointed",
            cmd.directory != cmdDirBefore
                && cmd.directory.lastPathComponent
                    == "Vectors 626")
        cmd.setAccount(nil)
        check("cmd-signed-out-defaults",
            cmd.account == nil
                && cmd.settings == .viewerDefaults
                && cmd.directory.lastPathComponent
                    == "unknown-account")

        // Viewer mode: signed out, fresh default, equal
        // no-op, firstRun flip in memory only, reset.
        let mode = MacViewerModeStore()
        check("mode-no-account", mode.account == nil)
        check("mode-fresh", mode.state == .fresh)
        mode.update(mode.state)
        check("mode-equal-noop", mode.state == .fresh)
        var modeNext = mode.state
        modeNext.firstRun = false
        mode.update(modeNext)
        check("mode-change", mode.state == modeNext)
        mode.resetToFreshDefault()
        check("mode-reset", mode.state == .fresh)
        mode.setAccount(nil)
        check("mode-setaccount-nil-noop",
            mode.account == nil && mode.state == .fresh)

        // LocalRegion: isolated defaults, toggles derive
        // status, stop clears enabled.
        let suite = "linkpoint.vectors626"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let region = LocalRegionStore(defaults: defaults)
        check("region-defaults",
            !region.enabled && !region.shareable
                && region.status == .stopped)
        region.enabled = true
        check("region-waiting",
            region.status == .waitingOnBase)
        region.shareable = true
        check("region-shareable", region.shareable)
        region.stop()
        check("region-stopped",
            !region.enabled && region.status == .stopped)
        defaults.removePersistentDomain(forName: suite)

        // Omnifilter: signed out, defaults, equal no-op,
        // enable in memory only, reset, directory
        // repoints with account.
        let omni = MacOmnifilterStore()
        check("omni-no-account", omni.account == nil)
        check("omni-defaults",
            omni.settings == .viewerDefaults)
        omni.update(omni.settings)
        check("omni-equal-noop",
            omni.settings == .viewerDefaults)
        var omniNext = omni.settings
        omniNext.enabled = true
        omni.update(omniNext)
        check("omni-change", omni.settings == omniNext)
        omni.resetToViewerDefaults()
        check("omni-reset",
            omni.settings == .viewerDefaults)
        let omniDirBefore = omni.directory
        omni.setAccount("Vectors 626")
        check("omni-directory-repointed",
            omni.directory != omniDirBefore
                && omni.directory.lastPathComponent
                    == "Vectors 626")
        omni.setAccount(nil)
        check("omni-signed-out-defaults",
            omni.account == nil
                && omni.settings == .viewerDefaults
                && omni.directory.lastPathComponent
                    == "unknown-account")
        return failures
    }
}

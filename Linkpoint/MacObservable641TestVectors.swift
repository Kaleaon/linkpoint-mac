import Foundation

// Mirror cycle 641 test vectors: @Observable batch 21
// (4 window models). No network, no session attach: the
// models are exercised detached, which is their honest
// not-connected state. CameraViewModel is not constructed
// here — its preset store reads the account file from
// Application Support; its migration is pinned by the
// policy checks + wrapper grep.

@MainActor
enum MacObservable641TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy641.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy641.migratedAfterBatch == 83)
        check("remaining-approx",
            MacObservablePolicy641.remainingApprox == 13)
        check("suppress-equal",
            MacObservablePolicy641.maySuppressAssignment(
                newEqualsCurrent: true))
        check("no-suppress-unequal",
            !MacObservablePolicy641.maySuppressAssignment(
                newEqualsCurrent: false))
        check("never-ignore-ui-read",
            !MacObservablePolicy641.mayIgnore(
                isReadByView: true))
        check("bindable-for-bindings",
            MacObservablePolicy641.needsBindable(
                bindsModelProperty: true))
        check("plain-for-readonly",
            !MacObservablePolicy641.needsBindable(
                bindsModelProperty: false))

        // Macro console detached: cannot run, refresh is a
        // stable no-op, detach repeatable.
        let macro = MacroConsoleViewModel()
        check("macro-detached",
            !macro.isAttached && !macro.canRun && macro.log.isEmpty)
        macro.refreshCallbacks()
        check("macro-refresh-stable", macro.callbacks.isEmpty)
        macro.detach()
        check("macro-detach-repeatable", !macro.isAttached)
        macro.commandLine = "/lua say \"hi\""
        check("macro-command-bindable",
            macro.commandLine == "/lua say \"hi\"")

        // Material editor detached: no face, no commit
        // target until a UUID is typed, resolve is stable.
        let material = MaterialEditorViewModel()
        check("material-detached",
            !material.isConnected && material.state == nil
                && material.commitTarget == nil)
        material.objectIdText = "00000000-0000-0000-0000-000000000001"
        material.sideText = "2"
        check("material-target-parses",
            material.commitTarget?.side == 2)
        material.detach()
        material.detach()
        check("material-detach-repeatable",
            material.state == nil && material.lastCommit == nil)

        // Text mode detached: verbs gated, refresh and
        // disconnect repeatable, lists stay empty.
        let text = TextModeViewModel()
        check("text-detached",
            !text.isAttached && !text.canRunVerbs
                && text.nearby.isEmpty && text.landmarks.isEmpty)
        text.refresh()
        check("text-refresh-detached-stable",
            text.nearby.isEmpty && text.grabbedLocalId == nil)
        text.resetOnDisconnected()
        text.resetOnDisconnected()
        check("text-reset-repeatable",
            !text.isAttached && text.lastMessage.isEmpty)
        return failures
    }
}

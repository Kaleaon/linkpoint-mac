import Foundation

// Mirror cycle 625 test vectors: @Observable batch 8
// (4 settings stores). Signed-out stores write nothing;
// macro's per-account store is exercised only with an
// equal update, which must not create its file.

@MainActor
enum MacObservable625TestVectors {
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) {
            if !ok { failures.append(name) }
        }
        check("batch-count",
            MacObservablePolicy625.batchStores.count == 4)
        check("migrated-after",
            MacObservablePolicy625.migratedAfterBatch == 31)
        check("remaining-approx",
            MacObservablePolicy625.remainingApprox == 65)
        check("suppress-equal-persisted",
            MacObservablePolicy625.maySuppressUpdate(
                newEqualsCurrent: true,
                equalValueAlreadyPersistedOrDefault: true))
        check("no-suppress-unequal",
            !MacObservablePolicy625.maySuppressUpdate(
                newEqualsCurrent: false,
                equalValueAlreadyPersistedOrDefault: true))
        check("never-ignore-ui-read",
            !MacObservablePolicy625.mayIgnore(
                isReadByView: true))

        // Macro: per-account store, equal update is a
        // no-op (and creates no file), script name is
        // derived from tracked settings.
        let macro = MacroSettingsStore(
            account: "Linkpoint Vectors 625")
        check("macro-account",
            macro.account == "Linkpoint Vectors 625")
        check("macro-script-name-derived",
            macro.scriptFileName
                == macro.settings.automationScriptName)
        let macroBefore = macro.settings
        macro.update(macro.settings)
        check("macro-equal-noop",
            macro.settings == macroBefore)

        // Camera presets: signed out, equal update
        // no-op, an active-name change applies in
        // memory only, reset restores defaults.
        let camera = CameraPresetStore()
        check("camera-no-account", camera.account == nil)
        check("camera-defaults",
            camera.settings == .viewerDefaults)
        camera.update(camera.settings)
        check("camera-equal-noop",
            camera.settings == .viewerDefaults)
        var cameraNext = camera.settings
        cameraNext.activeName = "Vectors 625"
        camera.update(cameraNext)
        check("camera-change",
            camera.settings == cameraNext)
        camera.resetToViewerDefaults()
        check("camera-reset",
            camera.settings == .viewerDefaults)
        camera.setAccount(nil)
        check("camera-setaccount-nil-noop",
            camera.account == nil)

        // Gamepad mapping: signed out, equal update
        // no-op, a stick-mode change applies in memory
        // only.
        let gamepad = MacGamepadMappingStore()
        check("gamepad-no-account",
            gamepad.account == nil)
        check("gamepad-defaults",
            gamepad.mapping == .viewerDefaults)
        gamepad.update(gamepad.mapping)
        check("gamepad-equal-noop",
            gamepad.mapping == .viewerDefaults)
        var gamepadNext = gamepad.mapping
        gamepadNext.leftStickMode =
            gamepadNext.leftStickMode == .slStrafe
                ? .slTurn : .slStrafe
        gamepad.update(gamepadNext)
        check("gamepad-change",
            gamepad.mapping == gamepadNext)
        gamepad.setAccount(nil)
        check("gamepad-setaccount-nil-noop",
            gamepad.account == nil)

        // Render settings: signed out, equal updates
        // no-op, a flag flip and an avatar exception
        // apply in memory only, clearing restores.
        let render = MacRenderSettingsStore()
        check("render-no-account", render.account == nil)
        check("render-defaults",
            render.settings == .viewerDefaults)
        check("render-exceptions-empty",
            render.exceptions == .empty)
        render.updateSettings(render.settings)
        render.updateExceptions(render.exceptions)
        check("render-equal-noop",
            render.settings == .viewerDefaults
                && render.exceptions == .empty)
        var renderNext = render.settings
        renderNext.friendsOnly = !renderNext.friendsOnly
        render.updateSettings(renderNext)
        check("render-flip",
            render.settings == renderNext)
        let avatar = UUID()
        render.setAvatarSetting(
            id: avatar, setting: .doNotRender)
        check("render-exception-set",
            render.exceptions != .empty)
        render.clearAvatarSetting(id: avatar)
        check("render-exception-cleared",
            render.exceptions == .empty)
        render.setAccount(nil)
        check("render-setaccount-nil-noop",
            render.account == nil)
        return failures
    }
}

import Foundation

// MARK: - FIRST XCODE BUILD: confirm the Kotlin/Native export spellings
//
// This file is the ONLY place (besides LinkpointBaseLoginService.swift
// and the Animesh/Macro/TextMode adapters) that touches the generated
// framework for the camera. It is written against the standard
// Kotlin/Native Obj-C export shapes for the base symbols named in
// docs/CAMERA-PRESETS-MACOS.md — it has NOT been compiled against a
// built framework (no Xcode on this VM; base Apple targets
// UNVERIFIED), and no live `ViewerSession` exists in the shell yet
// (cycle 1), so no live session exists to construct this adapter
// with. The adapter takes the session as an init parameter on
// purpose: it cannot be used before a session exists, and it never
// opens a UDP circuit or a login on its own.
//
// On the first Xcode build, open the generated header
// (LinkpointBase.framework/Headers/LinkpointBase-Swift.h — the module
// name itself is the first thing to confirm) and correct, in this
// file only:
//   * the `import` below and every `LinkpointBase.` qualification;
//   * `ViewerSession.cameraPresetSettings` — public `val
//     cameraPresetSettings: StateFlow<CameraPresetSettings>`
//     (ViewerSession.kt:526) and `ViewerSession.cameraState` —
//     public `val cameraState: StateFlow<CameraState>`
//     (ViewerSession.kt:535); this adapter reads `.value` on
//     demand, the way the voice adapter reads
//     `VoiceController.availability.value`. Live StateFlow
//     observation from Swift (a Combine-style subscription that
//     pushes every preset/state change) is UNPINNED — the session
//     cycle must confirm the subscription shape or keep calling
//     `refreshFromSession()` after every verb and on view-appear.
//     Until then the adapter never claims a value it did not read.
//   * `session.updateCameraPresetSettings(settings:)`
//     (ViewerSession.kt:2106), `loadCameraPresetSettings(text:)`
//     (:2111), `cameraPresetSettingsText()` (:2118),
//     `applyCameraPreset(name:)` (:2127), `saveCameraPreset(preset:)`
//     (:2148), `deleteCameraPreset(name:)` (:2162),
//     `resetCameraPresets()` (:2175), `updateCameraState(state:)`
//     (:2191), `leapCameraReply()` (:2201),
//     `dispatchLeapCamera(api:op:)` (:2206) — all plain (non-suspend)
//     functions, so no completion-handler shape to confirm.
//   * `LinkpointBase.CameraPresetSettings(activeName:customs:)` —
//     Kotlin data class, `customs` a Kotlin `List<CameraPreset>` →
//     NSArray; `LinkpointBase.CameraPreset(name:cameraOffset:
//     focusOffset:fovRadians:offsetScale:zoomFraction:)` — Kotlin
//     Float fields → Float, default arguments do NOT cross into
//     Swift, so every field is passed explicitly here;
//     `LinkpointBase.CameraOffset(x:y:z:)` — Floats;
//     `LinkpointBase.CameraState(position:rotation:focus:fovRadians:
//     mode:)`; `LinkpointBase.Vec3(x:y:z:)` / `LinkpointBase.Quat(
//     x:y:z:w:)` — the field names are the one thing this file
//     cannot guess from the Kotlin alone (the generated header
//     names them); `LinkpointBase.CameraMode` enum — Swift cases
//     `.thirdPerson` / `.mouselook` / `.flycam` / `.orbit`.
//   * `leapCameraReply()` returns a Kotlin `Map<String, Any?>` —
//     the adapter reads it as an NSDictionary and pulls the four
//     keys out as [NSNumber] / NSNumber, never assuming a shape
//     the header did not promise; a reply that does not parse
//     reads back as nil, not as invented numbers.
// Do NOT work around a mismatch by re-implementing the preset
// values, the resolve math, or the settings format in this file:
// the core owns them (`CameraPresets.swift` mirrors them for the
// UI only). The shell hands the core TEXT and presets and reads
// back the RESULT.

import LinkpointBase

// MARK: - The adapter

/// The camera half of the base session, behind a class the camera
/// window drives once a session is connected. Constructed with
/// the live `ViewerSession` — never before one exists.
///
/// Threading: the core holds the camera state on the session's
/// own coroutine scope; this adapter adds no thread of its own,
/// and the shell never drives the camera on a background thread.
/// Preset verbs are synchronous in the core (no suspend), so no
/// continuation shape is needed here.
final class LinkpointBaseCameraAdapter {
    private let session: LinkpointBase.ViewerSession

    init(session: LinkpointBase.ViewerSession) {
        self.session = session
    }

    // MARK: Settings

    /// Push the shell's settings into the core
    /// (`ViewerSession.updateCameraPresetSettings`). The shell
    /// persists them (`CameraPresetStore`); the core owns the shape
    /// and the defaults. Call on connect and after every
    /// Settings-window / camera-window change while connected.
    /// Settings are per-account and survive disconnect — the core
    /// never clears them.
    func applySettings(_ settings: MacCameraPresetSettings) {
        session.updateCameraPresetSettings(settings: settings.toBase())
    }

    /// Load the shell's per-account file text into the core
    /// (`ViewerSession.loadCameraPresetSettings`): null/blank
    /// text loads the viewer defaults. The camera window calls
    /// this on attach with the store's file text, so the session
    /// starts from the file the user already has — not from a
    /// fresh default that would silently drop their customs.
    func loadSettingsText(_ text: String?) {
        session.loadCameraPresetSettings(text: text)
    }

    /// The core's current settings, serialized for the shell's
    /// per-account file (`ViewerSession.cameraPresetSettingsText`).
    /// The window calls this after every verb that mutates the
    /// settings, so the file stays the core's state of record.
    func settingsText() -> String {
        session.cameraPresetSettingsText()
    }

    /// The core's current settings, as plain-Swift values
    /// (`ViewerSession.cameraPresetSettings.value`).
    func currentSettings() -> MacCameraPresetSettings {
        MacCameraPresetSettings(session.cameraPresetSettings.value)
    }

    // MARK: Preset verbs

    /// Applies the preset named [name]
    /// (`ViewerSession.applyCameraPreset`): resolves it against
    /// the session's tracked avatar position and body yaw,
    /// installs the resulting state, and makes it the active
    /// preset. Returns false (plus a core notice) when no preset
    /// of that name exists — the camera state is untouched by a
    /// failed apply.
    func applyPreset(named name: String) -> Bool {
        session.applyCameraPreset(name: name)
    }

    /// Saves a custom preset (replaces a custom of the same name,
    /// or a built-in by name — the official Save floater permits
    /// replacing a default; `resetPresets` restores it).
    /// Returns false (plus a core notice) when the name is blank.
    func savePreset(_ preset: MacCameraPreset) -> Bool {
        session.saveCameraPreset(preset: preset.toBase())
    }

    /// Deletes a custom preset by name. Built-ins cannot be
    /// deleted — returns false (plus a core notice); use
    /// `resetPresets` to restore a replaced default. Returns
    /// false when no custom of that name exists.
    func deletePreset(named name: String) -> Bool {
        session.deleteCameraPreset(name: name)
    }

    /// Restores the defaults: Rear View active, no customs;
    /// re-resolves the camera at the avatar
    /// (`ViewerSession.resetCameraPresets`).
    func resetPresets() {
        session.resetCameraPresets()
    }

    // MARK: Live camera drive + LEAP read-out

    /// The core's current camera state, as plain-Swift values
    /// (`ViewerSession.cameraState.value`). The window reads this
    /// after every verb and on appear: it is the state of record
    /// for the read-out, not the shell's last guess.
    func currentState() -> MacCameraState {
        MacCameraState(session.cameraState.value)
    }

    /// Replaces the live camera state
    /// (`ViewerSession.updateCameraState`): the shell drives this
    /// for mouselook / flycam / orbit / focus changes — the shell
    /// owns the live camera, the core holds the state of record
    /// for LEAP + consumers.
    func driveLiveCamera(_ state: MacCameraState) {
        session.updateCameraState(state: state.toBase())
    }

    /// The LEAP `getCamera` reply for the current camera state
    /// (`ViewerSession.leapCameraReply`): `position`, `rotation`
    /// [x,y,z,w], `fov` (radians), `focus_position` — agent
    /// coordinates, reals as Double. Read-only: the reply is for
    /// scripts and tools to read; the LEAP transport itself does
    /// not exist in core. A reply that does not parse reads back
    /// as nil, never as invented numbers.
    func leapCameraReply() -> MacLeapCameraReply? {
        guard let raw = session.leapCameraReply() as? NSDictionary else {
            return nil
        }
        guard let position = (raw["position"] as? [NSNumber])?.map({ $0.floatValue }),
              position.count == 3,
              let rotation = (raw["rotation"] as? [NSNumber])?.map({ $0.floatValue }),
              rotation.count == 4,
              let fov = (raw["fov"] as? NSNumber)?.floatValue,
              let focus = (raw["focus_position"] as? [NSNumber])?.map({ $0.floatValue }),
              focus.count == 3 else {
            return nil
        }
        return MacLeapCameraReply(
            position: MacVec3(x: position[0], y: position[1], z: position[2]),
            rotation: MacQuat(x: rotation[0], y: rotation[1], z: rotation[2], w: rotation[3]),
            fovRadians: fov,
            focusPosition: MacVec3(x: focus[0], y: focus[1], z: focus[2]))
    }

    /// Dispatches a LEAP-style camera request over the current
    /// state (`ViewerSession.dispatchLeapCamera`): the `getCamera`
    /// reply when [api] is "LLAgent" and [op] is "getCamera",
    /// nil for any other API or op. The caller routes unknown ops
    /// elsewhere — this adapter never answers them.
    func dispatchLeapCamera(api: String, op: String) -> MacLeapCameraReply? {
        guard let raw = session.dispatchLeapCamera(api: api, op: op) as? NSDictionary else {
            return nil
        }
        guard let position = (raw["position"] as? [NSNumber])?.map({ $0.floatValue }),
              position.count == 3,
              let rotation = (raw["rotation"] as? [NSNumber])?.map({ $0.floatValue }),
              rotation.count == 4,
              let fov = (raw["fov"] as? NSNumber)?.floatValue,
              let focus = (raw["focus_position"] as? [NSNumber])?.map({ $0.floatValue }),
              focus.count == 3 else {
            return nil
        }
        return MacLeapCameraReply(
            position: MacVec3(x: position[0], y: position[1], z: position[2]),
            rotation: MacQuat(x: rotation[0], y: rotation[1], z: rotation[2], w: rotation[3]),
            fovRadians: fov,
            focusPosition: MacVec3(x: focus[0], y: focus[1], z: focus[2]))
    }
}

// MARK: - Private mapping (Swift <-> core types)

private extension MacCameraPresetSettings {
    /// Maps the shell's settings onto the core's data class.
    /// FIRST XCODE BUILD: confirm the `CameraPresetSettings`
    /// constructor spelling and the `List<CameraPreset>` → NSArray
    /// bridging spelled here (see the banner).
    func toBase() -> LinkpointBase.CameraPresetSettings {
        LinkpointBase.CameraPresetSettings(
            activeName: activeName,
            customs: customs.map { $0.toBase() } as NSArray)
    }

    /// Maps the core's settings onto the plain-Swift shape.
    init(_ core: LinkpointBase.CameraPresetSettings) {
        let customs: [MacCameraPreset]
        if let raw = core.customs as? [LinkpointBase.CameraPreset] {
            customs = raw.map { MacCameraPreset($0) }
        } else {
            customs = []
        }
        self.init(activeName: core.activeName, customs: customs)
    }
}

private extension MacCameraPreset {
    /// Maps the shell's preset onto the core's data class. Every
    /// field is passed explicitly — Kotlin default arguments do
    /// not cross into Swift.
    func toBase() -> LinkpointBase.CameraPreset {
        LinkpointBase.CameraPreset(
            name: name,
            cameraOffset: LinkpointBase.CameraOffset(x: cameraOffset.x, y: cameraOffset.y, z: cameraOffset.z),
            focusOffset: LinkpointBase.CameraOffset(x: focusOffset.x, y: focusOffset.y, z: focusOffset.z),
            fovRadians: fovRadians,
            offsetScale: offsetScale,
            zoomFraction: zoomFraction)
    }

    init(_ core: LinkpointBase.CameraPreset) {
        self.init(
            name: core.name,
            cameraOffset: MacCameraOffset(core.cameraOffset),
            focusOffset: MacCameraOffset(core.focusOffset),
            fovRadians: core.fovRadians,
            offsetScale: core.offsetScale,
            zoomFraction: core.zoomFraction)
    }
}

private extension MacCameraOffset {
    init(_ core: LinkpointBase.CameraOffset) {
        self.init(x: core.x, y: core.y, z: core.z)
    }
}

private extension MacCameraState {
    // NOTE (cycle 47, F47.1): `toBase()` used to live here as a second,
    // private copy of `DirectorSessionAdapter.swift`'s internal
    // `MacCameraState.toBase()` — same signature, same values (the
    // Director copy builds each field through `MacVec3`/`MacQuat`/
    // `MacCameraMode.toBase()`; the results are identical). One
    // definition now, in `DirectorSessionAdapter.swift`; this
    // extension keeps only `init(_ core:)`, which has no twin.
    init(_ core: LinkpointBase.CameraState) {
        self.init(
            position: MacVec3(core.position),
            rotation: MacQuat(core.rotation),
            focus: MacVec3(core.focus),
            fovRadians: core.fovRadians,
            mode: MacCameraMode(core.mode))
    }
}

private extension MacVec3 {
    init(_ core: LinkpointBase.Vec3) {
        self.init(x: core.x, y: core.y, z: core.z)
    }
}

private extension MacQuat {
    init(_ core: LinkpointBase.Quat) {
        self.init(x: core.x, y: core.y, z: core.z, w: core.w)
    }
}

private extension MacCameraMode {
    // NOTE (cycle 47, F47.1): `toBase()` used to live here as a second,
    // private copy of `DirectorSessionAdapter.swift`'s internal
    // `MacCameraMode.toBase()` — the same four-case switch. One
    // definition now, in `DirectorSessionAdapter.swift`; this
    // extension keeps only `init(_ core:)`, which has no twin.
    init(_ core: LinkpointBase.CameraMode) {
        switch core {
        case .thirdPerson: self = .thirdPerson
        case .mouselook: self = .mouselook
        case .flycam: self = .flycam
        case .orbit: self = .orbit
        @unknown default: self = .thirdPerson
        }
    }
}

import AppKit
import Foundation
import SwiftUI

// MARK: - Camera presets + LEAP-style camera API (U-61, design §14) — macOS shell side
//
// The shared core owns the preset values, the resolve math, the
// settings format, and the LEAP reply shape (linkpoint-base remote
// main `fe95aaba` "U-61 camera presets + LEAP-style camera API
// (CORE side)", `src/commonMain/kotlin/app/linkpoint/core/scene/
// Camera.kt` + `LeapCamera.kt`, `ViewerSession.kt:2097-2206`).
// This file mirrors that surface in Swift and owns only the macOS
// half: persistence (the D56.5 pattern — the shell owns the file,
// the core owns the format) and the camera UI. The settings file
// is written in the core's exact `# linkpoint-camera-presets v1`
// format, line for line, so the same file round-trips through core
// `CameraPresetSettings.parse` — the shell never invents its own
// format. The resolve math lives here too, in pure Swift, so the
// camera window can show where a preset puts the camera WITHOUT
// a live session (the core's `resolve` is the same math; the two
// are checked against each other by the test vectors in
// docs/CAMERA-PRESETS-MACOS.md). The session adapter
// (`CameraSessionAdapter.swift`) is the only file that talks to
// the framework; nothing here touches it, so this file compiles
// without it.
//
// macOS file-access conventions: per-account data lives in the
// app's Application Support container —
// `~/Library/Application Support/Linkpoint/Cameras/<account>/` —
// created by the app itself, so no new sandbox entitlement and no
// security-scoped bookmark is needed for this one file. The file
// holds no secret (preset offsets and a FoV), so nothing here
// uses the Keychain.
//
// macOS parameters: the camera UI is a resizable desktop window
// (its own WindowGroup, opened from the Window menu or the
// session screen, Ctrl+⌘+C) plus a pane of the menu-bar Settings
// window (⌘,) — the iOS app has no menu bar, no Settings window
// and no separate camera window; its camera UI is a sheet
// instead. Mouse + keyboard first: Tab moves through the
// controls in order, Return commits a typed value, Escape closes
// the window (standard macOS behaviour). No touch targets, no
// safe areas, no sheets for the main window — a resizable
// desktop window, like the macro console and the text-mode
// window. The camera floater + FoV slider landed in cycle 11
// (`CameraFloater.swift` — zoom + FoV sliders, Esc edit-cancel,
// mode row); this chunk is the preset picker + custom save/apply/
// delete/reset + the live-camera drive + the read-only LEAP
// read-out, plus the floater on top of it.

// MARK: - Plain-Swift vector / quaternion math (mirror of core Math.kt)
//
// A minimal mirror of `Vec3` / `Quat` (`scene/Math.kt:5-52`) —
// only what the resolve math needs. The core owns the math; this
// is a transliteration so the window can resolve presets without
// a session. The test vectors (docs/CAMERA-PRESETS-MACOS.md T1–T8)
// check the Swift numbers against the core's `CameraTest` numbers
// exactly.

/// A 3-vector of Floats. Mirrors core `Vec3` (Math.kt:5-13):
/// `+` / `-` / `* scalar`, `dot`, `cross`, `length`,
/// `normalized` (zero vector normalises to (0, 0, 1), as the core
/// does).
struct MacVec3: Equatable {
    var x: Float
    var y: Float
    var z: Float

    static let zero = MacVec3(x: 0, y: 0, z: 0)

    static func + (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(x: a.x + b.x, y: a.y + b.y, z: a.z + b.z)
    }

    static func - (a: MacVec3, b: MacVec3) -> MacVec3 {
        MacVec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z)
    }

    static func * (v: MacVec3, s: Float) -> MacVec3 {
        MacVec3(x: v.x * s, y: v.y * s, z: v.z * s)
    }

    func dot(_ o: MacVec3) -> Float { x * o.x + y * o.y + z * o.z }

    func cross(_ o: MacVec3) -> MacVec3 {
        MacVec3(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x)
    }

    func length() -> Float { sqrt(dot(self)) }

    func normalized() -> MacVec3 {
        let l = length()
        return l > 1e-12 ? self * (1 / l) : MacVec3(x: 0, y: 0, z: 1)
    }
}

/// A quaternion (x, y, z, w). Mirrors core `Quat` (Math.kt:16-52):
/// `rotate` (the u-cross formula, Math.kt:24-28) and `aroundZ`
/// (Math.kt:46). Only unit quaternions are rotations here, as in
/// the core.
struct MacQuat: Equatable {
    var x: Float
    var y: Float
    var z: Float
    var w: Float

    static let identity = MacQuat(x: 0, y: 0, z: 0, w: 1)

    func rotate(_ v: MacVec3) -> MacVec3 {
        let u = MacVec3(x: x, y: y, z: z)
        let t = u.cross(v) * 2
        return v + t * w + u.cross(t)
    }

    static func aroundZ(_ angle: Float) -> MacQuat {
        MacQuat(x: 0, y: 0, z: sin(angle / 2), w: cos(angle / 2))
    }
}

// MARK: - Camera state + presets (mirror of core Camera.kt)

/// Which camera mode the camera is in. Mirrors core `CameraMode`
/// (Camera.kt:102-116). Mouselook is a mode, not a preset (D56.4).
enum MacCameraMode: Equatable {
    /// Third-person follow camera — the preset-resolvable mode.
    case thirdPerson
    /// First-person camera at the avatar's head.
    case mouselook
    /// Free-fly camera (not attached to the avatar).
    case flycam
    /// Orbit camera around a focus point — controller is U-66's job.
    case orbit
}

/// The camera's state of record: position and focus in agent
/// (region) coordinates, orientation as a quaternion, vertical
/// field of view in radians, and the mode. Mirrors core
/// `CameraState` (Camera.kt:128-191). `rotation` maps +X (the view
/// forward axis) onto the focus direction — see `lookAt`.
struct MacCameraState: Equatable {
    var position: MacVec3
    var rotation: MacQuat
    var focus: MacVec3
    var fovRadians: Float
    var mode: MacCameraMode

    /// The quaternion rotating +X onto the [target] direction
    /// from [eye], with +Z mapped onto the [up] component (up =
    /// (0,0,1) unless the view is near-vertical, where (0,1,0)
    /// is used). Degenerate (eye == target) returns identity.
    /// Mirrors core `CameraState.lookAt` (Camera.kt:143-190):
    /// orthonormal basis x = forward, z = up component, y = left;
    /// rotation matrix with columns [f | y | z], Shepperd's
    /// method. The convention is verified numerically by the test
    /// vectors: `q.rotate(+X)` must equal the normalized focus
    /// direction.
    static func lookAt(eye: MacVec3, target: MacVec3, up: MacVec3 = MacVec3(x: 0, y: 0, z: 1)) -> MacQuat {
        let forward = target - eye
        if forward.length() < 1e-6 { return .identity }
        let f = forward.normalized()
        let up0: MacVec3 = abs(f.z) > 0.999 ? MacVec3(x: 0, y: 1, z: 0) : up
        // Orthonormal basis: x = forward, z = up component, y = left.
        let z = (up0 - f * f.dot(up0)).normalized()
        let y = z.cross(f)
        // Rotation matrix with columns [f | y | z], Shepperd's method.
        let m00 = f.x; let m01 = y.x; let m02 = z.x
        let m10 = f.y; let m11 = y.y; let m12 = z.y
        let m20 = f.z; let m21 = y.z; let m22 = z.z
        let trace = m00 + m11 + m22
        if trace > 0 {
            let s = sqrt(trace + 1) * 2
            return MacQuat(x: (m21 - m12) / s, y: (m02 - m20) / s, z: (m10 - m01) / s, w: 0.25 * s)
        } else if m00 > m11 && m00 > m22 {
            let s = sqrt(1 + m00 - m11 - m22) * 2
            return MacQuat(x: 0.25 * s, y: (m01 + m10) / s, z: (m02 + m20) / s, w: (m21 - m12) / s)
        } else if m11 > m22 {
            let s = sqrt(1 + m11 - m00 - m22) * 2
            return MacQuat(x: (m01 + m10) / s, y: 0.25 * s, z: (m12 + m21) / s, w: (m02 - m20) / s)
        } else {
            let s = sqrt(1 + m22 - m00 - m11) * 2
            return MacQuat(x: (m02 + m20) / s, y: (m12 + m21) / s, z: 0.25 * s, w: (m10 - m01) / s)
        }
    }
}

/// One camera offset: x = forward axis (negative = behind the
/// avatar), y = side (positive = left), z = up. Mirrors core
/// `CameraOffset` (ViewerMode.kt:95).
struct MacCameraOffset: Equatable {
    var x: Float
    var y: Float
    var z: Float

    var asVec3: MacVec3 { MacVec3(x: x, y: y, z: z) }
}

/// One camera preset: the values the official viewer's preset
/// files carry. Mirrors core `CameraPreset` (Camera.kt:212-334).
struct MacCameraPreset: Equatable {
    /// The preset name as the viewer shows it ("Rear View", …).
    var name: String
    /// Offset from the focus point, avatar frame, metres — x =
    /// forward (negative = behind), y = side, z = up.
    var cameraOffset: MacCameraOffset
    /// Offset from the avatar root position, avatar frame,
    /// metres — same axes; unscaled by `offsetScale` and
    /// `zoomFraction`.
    var focusOffset: MacCameraOffset
    /// Vertical field of view, radians — the official
    /// `CameraAngle`, 60° by default.
    var fovRadians: Float = MacCameraPreset.defaultFovRadians
    /// `CameraOffsetScale` — scales the camera offset only.
    var offsetScale: Float = MacCameraPreset.defaultOffsetScale
    /// `CameraZoomFraction` — the zoom fraction the preset was
    /// saved at; multiplies the camera offset with `offsetScale`.
    var zoomFraction: Float = MacCameraPreset.defaultZoomFraction

    /// Resolves the preset into a `MacCameraState` for an avatar
    /// at [avatarPosition] facing [avatarRotation] — the viewer's
    /// third-person math (official viewer 26.5.1,
    /// `llagentcamera.cpp`, `calcCameraPositionTargetGlobal`):
    /// focus = avatar position + rotated focus offset; camera =
    /// focus + rotated camera offset × zoomFraction × offsetScale;
    /// the camera looks at the focus. Mirrors core
    /// `CameraPreset.resolve` (Camera.kt:225-240). Known delta
    /// (the core's honest limit): the viewer's live camera adds
    /// `mThirdPersonHeadOffset` on top of the frame centre; the
    /// core does not model it, so resolve starts from the avatar
    /// root position and the shell refines with head height.
    func resolve(avatarPosition: MacVec3, avatarRotation: MacQuat) -> MacCameraState {
        let focus = avatarPosition + avatarRotation.rotate(focusOffset.asVec3)
        let offset = avatarRotation.rotate(cameraOffset.asVec3 * (zoomFraction * offsetScale))
        let position = focus + offset
        return MacCameraState(
            position: position,
            rotation: MacCameraState.lookAt(eye: position, target: focus),
            focus: focus,
            fovRadians: fovRadians,
            mode: .thirdPerson)
    }

    /// The official `CameraAngle` — 60° in radians (F32 value from the preset files).
    static let defaultFovRadians: Float = 1.047197551
    /// The official `CameraOffsetScale` default.
    static let defaultOffsetScale: Float = 1.0
    /// The official `CameraZoomFraction` from the preset files.
    /// (The survey's 0.9 is the rounded settings default — the
    /// preset-file value is 0.90322577953338623, per the U-61
    /// landing record.)
    static let defaultZoomFraction: Float = 0.90322577953338623

    /// The default active preset — the official `PresetCameraActive` default.
    static let defaultActiveName = "Rear View"

    /// Front View — official preset file `Front.xml` at cf586871.
    static let front = MacCameraPreset(
        name: "Front View",
        cameraOffset: MacCameraOffset(x: 2.2, y: 0, z: 0),
        focusOffset: MacCameraOffset(x: 0, y: 0, z: 0))

    /// Rear View — official preset file `Rear.xml` at cf586871.
    static let rear = MacCameraPreset(
        name: "Rear View",
        cameraOffset: MacCameraOffset(x: -3.0, y: 0, z: 0.75),
        focusOffset: MacCameraOffset(x: 1.0, y: 0, z: 1.0))

    /// Side View — official preset file `Side.xml` at cf586871.
    static let side = MacCameraPreset(
        name: "Side View",
        cameraOffset: MacCameraOffset(x: -1.0, y: 0.7, z: 0.5),
        focusOffset: MacCameraOffset(x: 1.5, y: 0.7, z: 1.0))

    /// Over the shoulder, left — Penny Patton (Inara tutorial), scale 1.5.
    static let overShoulderLeft = MacCameraPreset(
        name: "Over the Shoulder — Left",
        cameraOffset: MacCameraOffset(x: -2.0, y: 0.4, z: -0.2),
        focusOffset: MacCameraOffset(x: 0.9, y: 0.7, z: 0.2),
        offsetScale: 1.5)

    /// Over the shoulder, centre — Penny Patton (Inara tutorial), scale 1.5.
    static let overShoulderCentre = MacCameraPreset(
        name: "Over the Shoulder — Centre",
        cameraOffset: MacCameraOffset(x: -2.0, y: 0, z: -0.2),
        focusOffset: MacCameraOffset(x: 0.9, y: 0, z: 0.2),
        offsetScale: 1.5)

    /// Over the shoulder, right — Penny Patton (Inara tutorial), scale 1.5.
    static let overShoulderRight = MacCameraPreset(
        name: "Over the Shoulder — Right",
        cameraOffset: MacCameraOffset(x: -2.0, y: -0.4, z: -0.2),
        focusOffset: MacCameraOffset(x: 0.9, y: -0.7, z: 0.2),
        offsetScale: 1.5)

    /// The six value-pinned built-ins (3 official + 3 Penny Patton).
    static let builtIns: [MacCameraPreset] = [
        .front, .rear, .side,
        .overShoulderLeft, .overShoulderCentre, .overShoulderRight,
    ]

    /// Looks a built-in up by name (exact, then case-insensitive).
    static func builtInByName(_ name: String) -> MacCameraPreset? {
        builtIns.first { $0.name == name }
            ?? builtIns.first { $0.name.lowercased() == name.lowercased() }
    }
}

/// The camera preset settings: the active preset name plus the
/// user's custom presets. Per-account; the shell owns the file,
/// the core owns the format (D56.5 pattern). Mirrors core
/// `CameraPresetSettings` (Camera.kt:344-378).
///
/// A custom may share a built-in's name — that replaces the
/// built-in (the official Save floater permits it); `reset`
/// restores the built-ins and drops the customs. Built-ins cannot
/// be deleted, only replaced and reset.
struct MacCameraPresetSettings: Equatable {
    var activeName: String = MacCameraPreset.defaultActiveName
    var customs: [MacCameraPreset] = []

    static let viewerDefaults = MacCameraPresetSettings()

    /// The default camera state: Rear View at the origin, facing +X.
    static var defaultState: MacCameraState {
        viewerDefaults.resolve(avatarPosition: .zero, avatarRotation: .identity)
    }

    /// The active preset: custom override first, then built-in, then Rear View.
    func activePreset() -> MacCameraPreset {
        customs.first { $0.name == activeName }
            ?? MacCameraPreset.builtInByName(activeName)
            ?? .rear
    }

    /// Looks any preset up by name (custom override first, then built-in).
    func presetByName(_ name: String) -> MacCameraPreset? {
        customs.first { $0.name == name } ?? MacCameraPreset.builtInByName(name)
    }

    /// Stores a custom preset (replaces a custom of the same name, or a built-in by name).
    func withCustom(_ preset: MacCameraPreset) -> MacCameraPresetSettings {
        MacCameraPresetSettings(
            activeName: activeName,
            customs: customs.filter { $0.name != preset.name } + [preset])
    }

    /// Drops a custom preset by name; built-ins are unaffected.
    func withoutCustom(_ name: String) -> MacCameraPresetSettings {
        MacCameraPresetSettings(activeName: activeName, customs: customs.filter { $0.name != name })
    }

    /// Restores the defaults: Rear View active, no customs.
    func reset() -> MacCameraPresetSettings { .viewerDefaults }

    /// Resolves the active preset for an avatar at [avatarPosition] facing [avatarRotation].
    func resolve(avatarPosition: MacVec3, avatarRotation: MacQuat) -> MacCameraState {
        activePreset().resolve(avatarPosition: avatarPosition, avatarRotation: avatarRotation)
    }

    /// All presets in display order: built-ins (with any custom
    /// override substituted by name), then customs that do not
    /// override a built-in.
    var displayPresets: [MacCameraPreset] {
        let builtInNames = Set(MacCameraPreset.builtIns.map { $0.name })
        var out = MacCameraPreset.builtIns.map { builtIn in
            customs.first { $0.name == builtIn.name } ?? builtIn
        }
        out += customs.filter { !builtInNames.contains($0.name) }
        return out
    }

    /// Serializes to the shell's per-account file format — the
    /// core's format, line for line
    /// (`CameraPresetSettings.serialize`, Camera.kt:308-320).
    func serialize() -> String {
        var lines = ["# linkpoint-camera-presets v1", "active=\(activeName)"]
        for preset in customs {
            lines.append("[preset \"\(preset.name)\"]")
            lines.append("camera_offset=\(preset.cameraOffset.x),\(preset.cameraOffset.y),\(preset.cameraOffset.z)")
            lines.append("focus_offset=\(preset.focusOffset.x),\(preset.focusOffset.y),\(preset.focusOffset.z)")
            lines.append("fov=\(preset.fovRadians)")
            lines.append("offset_scale=\(preset.offsetScale)")
            lines.append("zoom_fraction=\(preset.zoomFraction)")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Parses the per-account file format with the core's tolerant
    /// rules (`CameraPresetSettings.parse`, Camera.kt:332-378):
    /// blank lines, `#` comments and unknown keys are ignored; a
    /// missing or unparseable value fails safe to its default — an
    /// unknown active name fails safe to "Rear View", a bad number
    /// fails safe to the preset default. A custom block with a
    /// blank name is dropped. A broken custom keeps the preset
    /// defaults (camera offset Rear View's, focus offset Rear
    /// View's, FoV 60°, scale 1.0, zoom 0.90322577953338623).
    static func parse(_ text: String) -> MacCameraPresetSettings {
        var activeName = viewerDefaults.activeName
        var customs: [MacCameraPreset] = []
        var currentName: String? = nil
        var currentCamera = MacCameraOffset(x: -3.0, y: 0, z: 0.75)
        var currentFocus = MacCameraOffset(x: 1.0, y: 0, z: 1.0)
        var currentFov = MacCameraPreset.defaultFovRadians
        var currentScale = MacCameraPreset.defaultOffsetScale
        var currentZoom = MacCameraPreset.defaultZoomFraction

        func flush() {
            guard let name = currentName, !name.isEmpty else { return }
            customs.append(MacCameraPreset(
                name: name,
                cameraOffset: currentCamera,
                focusOffset: currentFocus,
                fovRadians: currentFov,
                offsetScale: currentScale,
                zoomFraction: currentZoom))
            currentName = nil
            currentCamera = MacCameraOffset(x: -3.0, y: 0, z: 0.75)
            currentFocus = MacCameraOffset(x: 1.0, y: 0, z: 1.0)
            currentFov = MacCameraPreset.defaultFovRadians
            currentScale = MacCameraPreset.defaultOffsetScale
            currentZoom = MacCameraPreset.defaultZoomFraction
        }

        func parseVec3(_ value: String) -> MacCameraOffset? {
            let parts = value.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3,
                  let x = Float(parts[0]), let y = Float(parts[1]), let z = Float(parts[2]) else {
                return nil
            }
            return MacCameraOffset(x: x, y: y, z: z)
        }

        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("[preset") {
                flush()
                // The name sits between the first pair of quotes:
                // `[preset "My View"]` — the core takes everything
                // after the first `"` up to the next `"`.
                if let firstQuote = line.firstIndex(of: "\"") {
                    let after = line[line.index(after: firstQuote)...]
                    let name = after.prefix(while: { $0 != "\"" })
                    currentName = String(name)
                } else {
                    currentName = ""
                }
                continue
            }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if currentName == nil {
                if key == "active" && !value.isEmpty { activeName = value }
            } else {
                switch key {
                case "camera_offset":
                    if let v = parseVec3(value) { currentCamera = v }
                case "focus_offset":
                    if let v = parseVec3(value) { currentFocus = v }
                case "fov":
                    if let v = Float(value) { currentFov = v }
                case "offset_scale":
                    if let v = Float(value) { currentScale = v }
                case "zoom_fraction":
                    if let v = Float(value) { currentZoom = v }
                default:
                    continue
                }
            }
        }
        flush()
        return MacCameraPresetSettings(activeName: activeName, customs: customs)
    }
}

// MARK: - LEAP getCamera read-out (mirror of core LeapCamera.kt)

/// The `getCamera` reply, in plain Swift: position, rotation
/// [x, y, z, w], fov (radians), focus position — all in agent
/// coordinates. Mirrors core `LeapCameraApi.getCameraReply`
/// (LeapCamera.kt:42-57). Read-only: the shell never writes a
/// camera through this surface, and the LEAP transport (child
/// process, stdin/stdout LLSD pumps) does not exist in core or
/// in this shell — this is the reply SHAPE, for scripts and
/// tools to read, not a transport.
struct MacLeapCameraReply: Equatable {
    var position: MacVec3
    var rotation: MacQuat
    var fovRadians: Float
    var focusPosition: MacVec3

    /// Builds the exact `getCamera` reply for [state].
    static func getCameraReply(state: MacCameraState) -> MacLeapCameraReply {
        MacLeapCameraReply(
            position: state.position,
            rotation: state.rotation,
            fovRadians: state.fovRadians,
            focusPosition: state.focus)
    }

    /// Answers a LEAP-style request: the reply for [state] when
    /// [api] is "LLAgent" and [op] is "getCamera", nil for any
    /// other API or op. Mirrors core `LeapCameraApi.dispatch`
    /// (LeapCamera.kt:65-68).
    static func dispatch(api: String, op: String, state: MacCameraState) -> MacLeapCameraReply? {
        guard api == apiName && op == opGetCamera else { return nil }
        return getCameraReply(state: state)
    }

    /// The event-API name the official viewer registers the camera ops under.
    static let apiName = "LLAgent"
    /// The op that reads the camera.
    static let opGetCamera = "getCamera"

    /// The reply as the official viewer's LLSD map would carry
    /// it — keys `position`, `rotation`, `fov`, `focus_position`,
    /// reals as Double — for display and for any future transport
    /// to send verbatim.
    var asMap: [String: Any] {
        [
            "position": [Double(position.x), Double(position.y), Double(position.z)],
            "rotation": [Double(rotation.x), Double(rotation.y), Double(rotation.z), Double(rotation.w)],
            "fov": Double(fovRadians),
            "focus_position": [Double(focusPosition.x), Double(focusPosition.y), Double(focusPosition.z)],
        ]
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the camera preset settings file for one account: loads
/// the stored settings (or the viewer defaults when nothing is
/// stored) and persists every change in the core's v1 format.
/// Settings are per-account, like the saved-account profiles —
/// they are NOT cleared on disconnect (base
/// `ViewerSession._cameraPresetSettings` is explicitly
/// "per-account preference, NOT cleared on connect/disconnect").
///
/// The store is deliberately file-based, not UserDefaults: the
/// settings file is a core-format file the user can read, copy,
/// or hand-edit. The directory is the app's Application Support
/// container (see the header note) — no entitlement, no
/// bookmark, no user-selected-file dance for this one file.
@MainActor
final class CameraPresetStore: ObservableObject {
    @Published private(set) var settings: MacCameraPresetSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate camera presets.
    private(set) var account: String?

    /// The account's Cameras directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `settings` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    private var directory: URL?

    private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("camera-presets.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacCameraPresetSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's presets must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("camera-presets.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacCameraPresetSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the camera window and the Settings pane; the session
    /// adapter picks the new value up on the next apply (or the
    /// caller applies it right away — see `CameraViewModel`).
    /// With no account (signed out) the value still updates in
    /// memory but is not written anywhere — there is no account
    /// to file it under.
    func update(_ newValue: MacCameraPresetSettings) {
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("Cameras")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own Cameras directory. Same sanitiser as the
    /// macro settings (U-59) and text mode (U-60) — the stores
    /// must agree, so an account maps to the same directory name
    /// in all of them.
    static func sanitizedAccount(_ account: String) -> String {
        var name = ""
        name.reserveCapacity(account.count)
        for scalar in account.unicodeScalars {
            if scalar == "/" || scalar == "\\" || scalar.value < 0x20 {
                name.append("-")
            } else {
                name.unicodeScalars.append(scalar)
            }
        }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "unknown-account" : name
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            NSLog("Linkpoint: could not save camera presets %@: %@", settingsURL.path, error.localizedDescription)
        }
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and
// no Settings window; its camera UI is a sheet instead). Mouse +
// keyboard first: Tab moves through the controls in order, Return
// commits a typed value, Escape closes the Settings window
// (standard macOS behaviour). No touch targets, no safe areas.
// The custom-preset editor lives in the Camera window
// (`CameraView`); this pane is the quick switcher — pick the
// active preset, reset to the viewer defaults, and edit the
// active preset's zoom and FoV with the floater's sliders
// (cycle 11, `CameraFloater.swift`).

struct CameraSettingsView: View {
    @ObservedObject var store: CameraPresetStore

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session
    /// (`updateCameraPresetSettings`). Nil until a session exists
    /// — the settings still persist locally without one.
    var onChange: ((MacCameraPresetSettings) -> Void)? = nil

    /// The active-preset editor (cycle 11 floater, Settings-pane
    /// half): the same slider draft as the Camera window's
    /// editor, so the pane edits the active preset's zoom and FoV
    /// without opening the window. Saving a built-in by name
    /// writes a custom override, exactly as the window editor
    /// does; Esc cancels the draft and snaps back.
    @State private var editingActive = false
    @State private var editDraft = CameraPresetEditDraft(preset: .rear, name: "")

    var body: some View {
        Form {
            Section("Camera preset") {
                Picker("Active preset", selection: Binding(
                    get: { store.settings.activeName },
                    set: { newValue in
                        var next = store.settings
                        next.activeName = newValue
                        store.update(next)
                        onChange?(next)
                    }
                )) {
                    ForEach(store.settings.displayPresets, id: \.name) { preset in
                        Text(preset.name).tag(preset.name)
                    }
                }
                .help("The camera preset the viewer applies — Rear View is the official default. Custom presets saved in the Camera window appear here too.")
                Text("FoV \(String(format: "%.1f", store.settings.activePreset().fovRadians * 180 / .pi))° · offset scale \(store.settings.activePreset().offsetScale, specifier: "%.2f") · zoom \(store.settings.activePreset().zoomFraction, specifier: "%.3f")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Edit active preset") {
                if editingActive {
                    CameraFloaterSliderRow(
                        label: "Zoom",
                        value: Binding(
                            get: { Double(editDraft.preset.zoomFraction) },
                            set: { editDraft.preset.zoomFraction = Float($0) }),
                        range: CameraFloaterRanges.zoomFraction,
                        step: CameraFloaterRanges.zoomStep,
                        fractionDigits: 3,
                        unit: "",
                        help: "Zoom fraction — multiplies the camera offset with the offset scale. The official default is 0.90322577953338623.")
                    CameraFloaterSliderRow(
                        label: "Field of view",
                        value: $editDraft.fovDegrees,
                        range: CameraFloaterRanges.fovDegrees,
                        step: CameraFloaterRanges.fovStep,
                        fractionDigits: 1,
                        unit: "°",
                        help: "Vertical field of view, in degrees. The official default is 60° (1.047197551 rad). Stored per preset as fov= in radians.")
                    HStack {
                        Button("Save") {
                            let next = store.settings.withCustom(editDraft.buildPreset())
                            store.update(next)
                            onChange?(next)
                            editingActive = false
                        }
                        .keyboardShortcut(.defaultAction)
                        .help("Save these zoom and FoV values onto the active preset. A built-in saved by name becomes a custom override until reset.")
                        Button("Cancel") {
                            editDraft.cancel()
                            editingActive = false
                        }
                        .keyboardShortcut(.cancelAction)
                        .help("Discard the unsaved slider edits and snap back to the active preset's saved values.")
                    }
                    .onExitCommand {
                        editDraft.cancel()
                        editingActive = false
                    }
                } else {
                    Button("Edit \(store.settings.activeName)'s zoom and FoV") {
                        let active = store.settings.activePreset()
                        editDraft = CameraPresetEditDraft(preset: active, name: active.name)
                        editingActive = true
                    }
                    .help("Open the zoom and FoV sliders for the active preset — the same editors as the Camera window's floater.")
                }
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore Rear View active, no custom presets.")
            } footer: {
                Text("The camera floater lives in the Camera window (Window menu, Ctrl+⌘+C): zoom + FoV sliders, Esc to cancel an edit, the mode row, and the live camera read-out. This pane switches presets and edits the active preset's zoom and FoV.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 240)
        // Picking another preset while the editor is open closes
        // it — the draft belongs to the previously active preset
        // and must never be saved onto the new one.
        .onChange(of: store.settings.activeName) { _ in
            editingActive = false
        }
    }
}

import AppKit
import Foundation
import Observation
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
@Observable
final class CameraPresetStore {
    private(set) var settings: MacCameraPresetSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate camera presets.
    private(set) var account: String?

    /// The account's Cameras directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `settings` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    @ObservationIgnored private var directory: URL?

    @ObservationIgnored private var settingsURL: URL?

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
        guard newValue != settings else { return }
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
            MacLog.e("camera", "could not save camera presets \(settingsURL.path)", error: error)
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
    var store: CameraPresetStore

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

// MARK: - CameraRig coupling (mirror cycle 415, Android 96331384)
//
// Pure-contract translation of the CameraRig coupling chunk of
// Android `96331384cc0617617a6f7446fd00bb86f71b55bb`
// (`core/.../scene/CameraRig.kt` +313/-25, new
// `CameraRigCouplingTest.kt` 233 lines), read fresh this cycle.
// macOS parameters: the trunk's touch drag becomes a mouse drag
// in points in the (future) world window — same coefficients,
// AppKit drag deltas instead of touch pixels; mode/preset
// commands belong on the menu bar / keyboard, not touch
// controls. No live world view or Filament-on-Metal camera
// consumes this yet, so this is pinned policy + vectors, not a
// running-renderer claim. Apple proof pending (no Xcode here).

/// Trunk `CameraMode` at 96331384: ORBIT relabelled "Follow",
/// FOCUS "Free Orbit", FREE_PAN "Camera Pan".
enum MacCameraRigMode: Equatable {
    /// Locked behind the avatar's head; camera turn turns avatar.
    case follow
    /// First-person; camera turn turns avatar.
    case mouselook
    /// Camera-only orbit; never moves/turns the avatar.
    case freeOrbit
    /// Camera-only pan; dragging never moves the avatar.
    case cameraPan

    var label: String {
        switch self {
        case .follow: return "Follow"
        case .mouselook: return "Mouselook"
        case .freeOrbit: return "Free Orbit"
        case .cameraPan: return "Camera Pan"
        }
    }

    /// Trunk `couplesAvatarHeading`: ORBIT || MOUSELOOK only.
    var couplesAvatarHeading: Bool {
        self == .follow || self == .mouselook
    }
}

/// Trunk `CameraSnapPreset`, values verbatim.
enum MacCameraSnapPreset: Equatable {
    case behind, shoulder, front, left, right, overhead

    var label: String {
        switch self {
        case .behind: return "Behind"
        case .shoulder: return "Shoulder"
        case .front: return "Front"
        case .left: return "Left"
        case .right: return "Right"
        case .overhead: return "Overhead"
        }
    }

    var yawOffsetRad: Float {
        switch self {
        case .behind, .overhead: return 0
        case .shoulder: return 0.24
        case .front: return Float.pi
        case .left: return Float.pi / 2
        case .right: return -Float.pi / 2
        }
    }

    var pitchRad: Float {
        switch self {
        case .behind: return MacCameraRigState.defaultPitch
        case .shoulder, .left, .right: return 0.18
        case .front: return 0.14
        case .overhead: return 1.15
        }
    }

    var distanceMeters: Float {
        switch self {
        case .behind: return MacCameraRigState.defaultDistance
        case .shoulder: return 3.2
        case .front: return 3.8
        case .left, .right: return 4.6
        case .overhead: return 12.0
        }
    }

    var decouplesAvatar: Bool {
        switch self {
        case .front, .left, .right: return true
        case .behind, .shoulder, .overhead: return false
        }
    }
}

/// Trunk `CameraSnapAngle`: `yaw|pitch|distance|1-or-0`.
struct MacCameraSnapAngle: Equatable {
    var yawOffsetRad: Float
    var pitchRad: Float
    var distanceMeters: Float
    var decouplesAvatar: Bool

    func serialize() -> String {
        "\(yawOffsetRad)|\(pitchRad)|\(distanceMeters)|\(decouplesAvatar ? 1 : 0)"
    }

    static func parse(_ raw: String?) -> MacCameraSnapAngle? {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let parts = raw.trimmingCharacters(in: .whitespaces)
            .split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count == 4,
              let yaw = Float(parts[0]), yaw.isFinite,
              let pitch = Float(parts[1]), pitch.isFinite,
              let dist = Float(parts[2]), dist.isFinite else { return nil }
        let decouples: Bool
        switch parts[3] {
        case "1", "true": decouples = true
        case "0", "false": decouples = false
        default: return nil
        }
        return MacCameraSnapAngle(
            yawOffsetRad: MacCameraRigState.wrapAngle(yaw),
            pitchRad: min(max(pitch, -0.45), 1.42),
            distanceMeters: min(max(dist, MacCameraRigState.minDistance),
                                 MacCameraRigState.maxDistance),
            decouplesAvatar: decouples)
    }
}

/// Trunk `CameraMovementStep`.
struct MacCameraMovementStep: Equatable {
    var shouldDispatch: Bool
    var avatarYaw: Float
    var effectiveTurn: Int
}

/// The coupling-relevant slice of trunk `CameraRig` as a pure
/// value. Stereo/cubemap/pose resolution is outside this chunk.
struct MacCameraRigState: Equatable {
    static let minDistance: Float = 1.2
    static let maxDistance: Float = 64
    static let defaultDistance: Float = 7.5
    static let defaultPitch: Float = 0.32

    /// Cycle 504 (PR #324): crossing the mouselook
    /// boundary negates+clamps pitch centrally here;
    /// helpers only assign mode (no double-negation),
    /// same-mode assignment is idempotent, and any
    /// actual change resets the zoom-out accumulator.
    var mode: MacCameraRigMode = .follow {
        didSet {
            if oldValue != mode {
                pitch = MacMouselookPitch504.transitionPitch(
                    from: oldValue, to: mode, pitch: pitch)
                mouselookZoomOutAccum = 0
            }
        }
    }
    var yaw: Float = 0
    var pitch: Float = MacCameraRigState.defaultPitch
    var distance: Float = MacCameraRigState.defaultDistance
    var freeOffset: MacVec3 = .zero
    /// 0 = directly behind the avatar's head (coupled modes).
    var lockedYawOffset: Float = 0
    /// Cumulative mouselook zoom-out (cycle 504).
    var mouselookZoomOutAccum: Float = 0

    /// Raw mode+pitch restore (Android copyFrom /
    /// applyBookmark bypass): pitch is assigned after
    /// mode, so the stored sign convention survives.
    mutating func restoreRaw(mode newMode: MacCameraRigMode,
                             pitch rawPitch: Float) {
        mode = newMode
        pitch = MacMouselookPitch504.rawRestorePitch(
            pitch: rawPitch)
        mouselookZoomOutAccum = 0
    }

    /// Wrap into (-pi, pi]; non-finite becomes 0 (trunk verbatim).
    static func wrapAngle(_ radians: Float) -> Float {
        if !radians.isFinite { return 0 }
        let twoPi = Float(2 * Double.pi)
        var a = (radians + Float.pi).truncatingRemainder(dividingBy: twoPi)
        if a < 0 { a += twoPi }
        return a - Float.pi
    }

    /// Cycle 504: positive deltaPitch tilts up in
    /// every mode (sign lives here, not at drag sites).
    mutating func orbit(deltaYaw: Float, deltaPitch: Float) {
        yaw = Self.wrapAngle(yaw + deltaYaw)
        pitch = MacMouselookPitch504.orbitPitch(
            mouselook: mode == .mouselook, pitch: pitch,
            deltaPitch: deltaPitch)
    }

    /// Mouse-drag translation of trunk `handleTouchDrag`:
    /// cameraPan pans (yaw untouched); every other mode
    /// orbits at -0.006 rad/pt yaw and a unified
    /// -0.004 rad/pt pitch delta (cycle 504).
    mutating func handleMouseDrag(deltaXPoints: Float, deltaYPoints: Float) {
        if deltaXPoints == 0 && deltaYPoints == 0 { return }
        if mode == .cameraPan {
            let panScale = min(max(distance * 0.0022, 0.006), 0.09)
            pan(deltaRight: -deltaXPoints * panScale,
                deltaUp: deltaYPoints * panScale)
        } else {
            orbit(
                deltaYaw: MacMouselookPitch504
                    .mouseDragYawDelta(deltaXPoints: deltaXPoints),
                deltaPitch: MacMouselookPitch504
                    .mouseDragPitchDelta(
                        deltaYPoints: deltaYPoints))
        }
    }

    mutating func pan(deltaRight: Float, deltaUp: Float) {
        if mode != .cameraPan {
            mode = .cameraPan
            freeOffset = .zero
        }
        freeOffset = MacVec3(
            x: freeOffset.x + sin(yaw) * deltaRight,
            y: freeOffset.y - cos(yaw) * deltaRight,
            z: freeOffset.z + deltaUp)
    }

    /// Cycle 504: cumulative zoom-out past 0.2 m exits
    /// mouselook (zoom-in resets the accumulator);
    /// mode assignment flips pitch via didSet. RLVa
    /// distance limits are not modelled on this rig.
    mutating func zoom(deltaMeters: Float) {
        guard deltaMeters.isFinite else { return }
        if mode == .mouselook {
            if deltaMeters > 0 {
                mouselookZoomOutAccum += deltaMeters
                if mouselookZoomOutAccum
                    > MacMouselookPitch504.zoomOutExitMeters {
                    mouselookZoomOutAccum = 0
                    mode = .follow
                    lockedYawOffset = 0
                    distance = min(max(2.5, Self.minDistance),
                                   Self.maxDistance)
                }
            } else if deltaMeters < 0 {
                mouselookZoomOutAccum = 0
            }
            return
        }
        distance = min(max(distance + deltaMeters, Self.minDistance),
                       Self.maxDistance)
        if distance <= Self.minDistance + 0.05 && deltaMeters < 0
            && mode == .follow {
            mouselookZoomOutAccum = 0
            mode = .mouselook
            lockedYawOffset = 0
        }
    }

    mutating func enterMovementFollow(avatarYaw: Float) {
        mode = .follow
        freeOffset = .zero
        lockedYawOffset = 0
        yaw = Self.wrapAngle(avatarYaw)
    }

    mutating func enterCameraOnlyOrbit() {
        mode = .freeOrbit
        freeOffset = .zero
    }

    mutating func enterCameraOnlyPan() {
        if mode != .cameraPan {
            mode = .cameraPan
            freeOffset = .zero
        }
    }

    mutating func toggleMouselook() {
        // Pitch negation+clamp is the mode didSet's
        // job (cycle 504) — no flip here.
        mouselookZoomOutAccum = 0
        if mode == .mouselook {
            mode = .follow
            lockedYawOffset = 0
            freeOffset = .zero
            distance = max(distance, 4.5)
        } else {
            mode = .mouselook
            lockedYawOffset = 0
            freeOffset = .zero
        }
    }

    /// Trunk order: Follow -> Free Orbit -> Camera Pan ->
    /// Mouselook -> Follow.
    mutating func cycleMode(avatarYaw: Float? = nil) {
        switch mode {
        case .follow: mode = .freeOrbit
        case .freeOrbit: mode = .cameraPan
        case .cameraPan: mode = .mouselook
        case .mouselook: mode = .follow
        }
        freeOffset = .zero
        switch mode {
        case .follow:
            lockedYawOffset = 0
            if let avatarYaw { yaw = Self.wrapAngle(avatarYaw) }
        case .mouselook:
            lockedYawOffset = 0
            if let avatarYaw { yaw = Self.wrapAngle(avatarYaw) }
        case .freeOrbit, .cameraPan:
            break
        }
    }

    mutating func snapToPreset(_ preset: MacCameraSnapPreset,
                               avatarYaw: Float) {
        freeOffset = .zero
        if preset.decouplesAvatar {
            mode = .freeOrbit
            lockedYawOffset = 0
        } else {
            mode = .follow
            lockedYawOffset = preset.yawOffsetRad
        }
        yaw = Self.wrapAngle(avatarYaw + preset.yawOffsetRad)
        pitch = min(max(preset.pitchRad, -0.45), 1.42)
        distance = min(max(preset.distanceMeters, Self.minDistance),
                       Self.maxDistance)
    }

    mutating func snapToCustomAngle(_ angle: MacCameraSnapAngle,
                                    avatarYaw: Float) {
        freeOffset = .zero
        if angle.decouplesAvatar {
            mode = .freeOrbit
            lockedYawOffset = 0
        } else {
            mode = .follow
            lockedYawOffset = Self.wrapAngle(angle.yawOffsetRad)
        }
        yaw = Self.wrapAngle(avatarYaw + angle.yawOffsetRad)
        pitch = min(max(angle.pitchRad, -0.45), 1.42)
        distance = min(max(angle.distanceMeters, Self.minDistance),
                       Self.maxDistance)
    }

    func captureCustomAngle(avatarYaw: Float) -> MacCameraSnapAngle {
        MacCameraSnapAngle(
            yawOffsetRad: Self.wrapAngle(yaw - avatarYaw),
            pitchRad: MacMouselookPitch504.capturePitch(
                mouselook: mode == .mouselook, pitch: pitch),
            distanceMeters: min(max(distance, Self.minDistance),
                                 Self.maxDistance),
            decouplesAvatar: !mode.couplesAvatarHeading)
    }

    func avatarHeadingForMovement(currentAvatarYaw: Float) -> Float {
        mode.couplesAvatarHeading
            ? Self.wrapAngle(yaw - lockedYawOffset)
            : Self.wrapAngle(currentAvatarYaw)
    }

    mutating func resetToDefault(avatarYaw: Float? = nil) {
        mode = .follow
        freeOffset = .zero
        lockedYawOffset = 0
        distance = Self.defaultDistance
        pitch = Self.defaultPitch
        if let avatarYaw { yaw = Self.wrapAngle(avatarYaw) }
    }

    /// Trunk `resolveMovementStep`, decision-for-decision:
    /// coupled turn emits +/-1 past 0.03 rad (0.02 with input)
    /// while autopilot-idle; camera-only modes never change
    /// avatarYaw; a finished turn pulse dispatches one clean
    /// turn=0 settle frame; explicit turn always wins.
    static func resolveMovementStep(
        mode: MacCameraRigMode,
        cameraYaw: Float,
        lockedYawOffset: Float,
        currentAvatarYaw: Float,
        lastDispatchedAvatarYaw: Float,
        hasMovementInput: Bool,
        explicitTurn: Int,
        stateChanged: Bool,
        moveRefreshDue: Bool,
        autoPilotIdle: Bool,
        cameraTurnPulseActive: Bool
    ) -> MacCameraMovementStep {
        let coupled = mode.couplesAvatarHeading
        let targetAvatarYaw = coupled
            ? wrapAngle(cameraYaw - lockedYawOffset)
            : wrapAngle(currentAvatarYaw)
        let yawDelta = wrapAngle(targetAvatarYaw - lastDispatchedAvatarYaw)
        let yawThreshold: Float = hasMovementInput ? 0.02 : 0.03
        let avatarYawChanged = coupled && abs(yawDelta) > yawThreshold
        let effectiveTurn: Int
        if explicitTurn != 0 {
            effectiveTurn = explicitTurn
        } else if avatarYawChanged && autoPilotIdle {
            effectiveTurn = yawDelta > 0 ? 1 : -1
        } else {
            effectiveTurn = 0
        }
        let turnSettled = !avatarYawChanged && !hasMovementInput
            && cameraTurnPulseActive
        let shouldDispatch = stateChanged
            || (hasMovementInput && (moveRefreshDue || avatarYawChanged))
            || (avatarYawChanged && autoPilotIdle)
            || turnSettled
        return MacCameraMovementStep(
            shouldDispatch: shouldDispatch,
            avatarYaw: targetAvatarYaw,
            effectiveTurn: effectiveTurn)
    }
}

// MARK: - CameraRig coupling test vectors (cycle 415)
//
// The four trunk `CameraRigCouplingTest` cases, same inputs
// and expectations, mouse-drag in place of touch-drag. The
// trunk's resolveMono eye-pose asserts are not mirrored (pose
// resolution is outside this chunk); behind-head is pinned by
// yaw == avatarYaw + lockedYawOffset == 0 instead.

enum MacCameraRigCouplingTestVectors {
    static func checkAll() -> [String] {
        checkMovementFollowCouples()
            + checkCameraOnlyNeverTurnsAvatar()
            + checkSnapPresets()
            + checkCustomAngleRoundTrip()
    }

    private static func near(_ a: Float, _ b: Float,
                             _ tol: Float = 1e-4) -> Bool {
        abs(a - b) <= tol
    }

    private static func step(
        _ rig: MacCameraRigState, current: Float, last: Float,
        pulse: Bool = false
    ) -> MacCameraMovementStep {
        MacCameraRigState.resolveMovementStep(
            mode: rig.mode, cameraYaw: rig.yaw,
            lockedYawOffset: rig.lockedYawOffset,
            currentAvatarYaw: current,
            lastDispatchedAvatarYaw: last,
            hasMovementInput: false, explicitTurn: 0,
            stateChanged: false, moveRefreshDue: false,
            autoPilotIdle: true, cameraTurnPulseActive: pulse)
    }

    static func checkMovementFollowCouples() -> [String] {
        var f: [String] = []
        var rig = MacCameraRigState()
        rig.enterMovementFollow(avatarYaw: 0)
        if rig.mode != .follow || !rig.mode.couplesAvatarHeading {
            f.append("follow mode must couple")
        }
        if !near(rig.lockedYawOffset, 0, 1e-5) || !near(rig.yaw, 0) {
            f.append("follow must lock behind head (offset 0)")
        }
        rig.handleMouseDrag(deltaXPoints: -60, deltaYPoints: 0)
        if !(rig.yaw > 0.2) { f.append("drag must turn camera yaw") }
        let turn = step(rig, current: 0, last: 0)
        if !turn.shouldDispatch || !near(turn.avatarYaw, rig.yaw)
            || turn.effectiveTurn != 1 {
            f.append("coupled drag must dispatch turn +1 at camera yaw")
        }
        let settle = step(rig, current: turn.avatarYaw,
                          last: turn.avatarYaw, pulse: true)
        if !settle.shouldDispatch || settle.effectiveTurn != 0
            || !near(settle.avatarYaw, rig.yaw) {
            f.append("finished pulse must dispatch one turn=0 settle")
        }
        let idle = step(rig, current: turn.avatarYaw,
                        last: turn.avatarYaw)
        if idle.shouldDispatch || idle.effectiveTurn != 0 {
            f.append("settled idle must not dispatch")
        }
        return f
    }

    static func checkCameraOnlyNeverTurnsAvatar() -> [String] {
        var f: [String] = []
        var rig = MacCameraRigState()
        let avatarYaw: Float = 0.75
        rig.enterMovementFollow(avatarYaw: avatarYaw)
        rig.enterCameraOnlyPan()
        if rig.mode != .cameraPan || rig.mode.couplesAvatarHeading {
            f.append("camera pan must decouple")
        }
        let yawBefore = rig.yaw
        rig.handleMouseDrag(deltaXPoints: 120, deltaYPoints: -80)
        if !near(rig.yaw, yawBefore, 1e-5) {
            f.append("pan drag must not change yaw")
        }
        if !(abs(rig.freeOffset.x) > 1e-3 || abs(rig.freeOffset.y) > 1e-3)
            || !(abs(rig.freeOffset.z) > 1e-3) {
            f.append("pan drag must move freeOffset")
        }
        let panStep = step(rig, current: avatarYaw, last: avatarYaw)
        if panStep.shouldDispatch || panStep.effectiveTurn != 0
            || !near(panStep.avatarYaw, avatarYaw, 1e-5) {
            f.append("pan must never dispatch avatar turn")
        }
        rig.enterCameraOnlyOrbit()
        if rig.mode != .freeOrbit || rig.mode.couplesAvatarHeading {
            f.append("free orbit must decouple")
        }
        rig.handleMouseDrag(deltaXPoints: -200, deltaYPoints: 40)
        if !(abs(MacCameraRigState.wrapAngle(rig.yaw - avatarYaw)) > 0.5) {
            f.append("free orbit drag must orbit camera")
        }
        let orbitStep = step(rig, current: avatarYaw, last: avatarYaw)
        if orbitStep.shouldDispatch || orbitStep.effectiveTurn != 0
            || !near(orbitStep.avatarYaw, avatarYaw, 1e-5)
            || !near(rig.avatarHeadingForMovement(
                        currentAvatarYaw: avatarYaw), avatarYaw, 1e-5) {
            f.append("free orbit must never turn avatar")
        }
        return f
    }

    static func checkSnapPresets() -> [String] {
        var f: [String] = []
        var rig = MacCameraRigState()
        let avatarYaw: Float = 1.0
        rig.snapToPreset(.front, avatarYaw: avatarYaw)
        let frontYaw = rig.yaw
        if rig.mode != .freeOrbit
            || !near(frontYaw, MacCameraRigState.wrapAngle(
                        avatarYaw + Float.pi)) {
            f.append("front must snap decoupled to avatarYaw+pi")
        }
        rig.snapToPreset(.front, avatarYaw: avatarYaw)
        if !near(rig.yaw, frontYaw, 1e-5)
            || !near(rig.avatarHeadingForMovement(
                        currentAvatarYaw: avatarYaw), avatarYaw, 1e-5) {
            f.append("repeated front must not drift or turn avatar")
        }
        rig.snapToPreset(.left, avatarYaw: avatarYaw)
        if rig.mode != .freeOrbit
            || !near(rig.yaw, MacCameraRigState.wrapAngle(
                        avatarYaw + Float.pi / 2)) {
            f.append("left must snap decoupled to +pi/2")
        }
        rig.snapToPreset(.right, avatarYaw: avatarYaw)
        if rig.mode != .freeOrbit
            || !near(rig.yaw, MacCameraRigState.wrapAngle(
                        avatarYaw - Float.pi / 2)) {
            f.append("right must snap decoupled to -pi/2")
        }
        rig.snapToPreset(.shoulder, avatarYaw: avatarYaw)
        if rig.mode != .follow
            || !near(rig.avatarHeadingForMovement(
                        currentAvatarYaw: avatarYaw), avatarYaw) {
            f.append("shoulder must stay coupled at avatar heading")
        }
        rig.snapToPreset(.overhead, avatarYaw: avatarYaw)
        if rig.mode != .follow || !near(rig.distance, 12.0) {
            f.append("overhead must be coupled at 12 m")
        }
        rig.resetToDefault(avatarYaw: avatarYaw)
        if rig.mode != .follow || !near(rig.yaw, avatarYaw)
            || !near(rig.lockedYawOffset, 0, 1e-5)
            || !near(rig.pitch, MacCameraRigState.defaultPitch)
            || !near(rig.distance, MacCameraRigState.defaultDistance)
            || rig.freeOffset != .zero {
            f.append("reset must restore locked-behind-head default")
        }
        return f
    }

    static func checkCustomAngleRoundTrip() -> [String] {
        var f: [String] = []
        var rig = MacCameraRigState()
        let avatarYaw: Float = -0.6
        rig.enterCameraOnlyOrbit()
        rig.yaw = MacCameraRigState.wrapAngle(avatarYaw + 1.25)
        rig.pitch = 0.55
        rig.distance = 9.25
        let captured = rig.captureCustomAngle(avatarYaw: avatarYaw)
        guard let parsed = MacCameraSnapAngle.parse(captured.serialize())
        else { return ["custom angle must round-trip"] }
        if !near(parsed.yawOffsetRad, captured.yawOffsetRad)
            || !near(parsed.pitchRad, captured.pitchRad)
            || !near(parsed.distanceMeters, captured.distanceMeters)
            || parsed.decouplesAvatar != captured.decouplesAvatar {
            f.append("custom angle fields must round-trip")
        }
        rig.resetToDefault(avatarYaw: 2.0)
        rig.snapToCustomAngle(parsed, avatarYaw: 2.0)
        if rig.mode != .freeOrbit
            || !near(rig.yaw, MacCameraRigState.wrapAngle(2.0 + 1.25))
            || !near(rig.pitch, 0.55) || !near(rig.distance, 9.25) {
            f.append("custom angle must preserve relative offset")
        }
        if MacCameraSnapAngle.parse("") != nil
            || MacCameraSnapAngle.parse("bad|data") != nil
            || MacCameraSnapAngle.parse("NaN|0.2|5.0|1") != nil
            || MacCameraSnapAngle.parse("0.2|0.2|5.0|maybe") != nil {
            f.append("malformed custom angles must be rejected")
        }
        guard let clamped = MacCameraSnapAngle.parse("0.0|9.0|500.0|0")
        else { return f + ["clamped custom angle must parse"] }
        if !near(clamped.pitchRad, 1.42)
            || !near(clamped.distanceMeters,
                     MacCameraRigState.maxDistance)
            || clamped.decouplesAvatar {
            f.append("out-of-range custom angle must clamp")
        }
        return f
    }
}

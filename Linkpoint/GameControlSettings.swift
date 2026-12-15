import Foundation
import Observation
import SwiftUI

// MARK: - Game-controller settings (U-55, design §14) — macOS shell side
//
// The core owns the model, the defaults, and the calibration
// (`input/GameControl.kt`, base f251ca87); the shell owns only
// the macOS half: persistence (the D56.5 pattern — the shell owns
// the file, the core owns the format) and the settings UI. Unlike
// the macro settings, there is NO core file format for game
// control to mirror — the core's engine holds its axis options
// and mappings in memory, and the shell pushes its settings into
// them through `MacGameControlSessionAdapter.applySettings` — so
// this file's format is the shell's own, key=value text in the
// TextMode/Macro precedent, and the parse is tolerant: a missing
// or unparseable value fails safe to its default.
//
// macOS file-access conventions: per-account data lives in the
// app's Application Support container —
// `~/Library/Application Support/Linkpoint/GameControl/<account>/`
// — created by the app itself, so no new sandbox entitlement and
// no security-scoped bookmark is needed (gamepad input itself
// needs no entitlement either — GCController is a framework call,
// not a sandbox capability; see docs/GAME-CONTROL-MACOS.md).
//
// Keychain: there is NO secret in this chunk, so nothing here uses
// the Keychain.

/// The game-controller settings as the macOS shell holds them.
/// Send them to the core through
/// `MacGameControlSessionAdapter.applySettings(_:)`; never hand the
/// shell's copy to the session directly.
struct MacGameControlSettings: Codable, Equatable {
    /// Whether controller input is fed to the session at all.
    /// OFF means the adapter polls nothing and feeds nothing —
    /// the keyboard + mouse stay the only inputs.
    var enabled: Bool = true

    /// The mode the controller starts in on attach. The live mode
    /// can change while connected (the misc dispatch flips it for
    /// mouselook / flycam / cursor); this is the default it returns
    /// to on the next attach. Never NONE: NONE sends nothing.
    var defaultMode: MacGameControlMode = .avatar

    /// Shell-side sensitivity (the core's `speedFactor` is a
    /// camera-side multiplier the core does NOT apply to the
    /// amplitudes, so the shell applies its own): the fed axes are
    /// multiplied by this before they reach the core, clamped to
    /// [-1, 1]. Range [0.5, 2.0], the core's speed-factor range.
    var sensitivity: Float = 1

    /// Per-canonical-axis dead zone, in raw S16 units (0...16384,
    /// the core's MAX_DEAD_ZONE; default 2048, the viewer's
    /// DEFAULT_AXIS_DEAD_ZONE). Index order is the canonical axis
    /// order: leftX, leftY, rightX, rightY, leftTrigger,
    /// rightTrigger. Pushed into the core engine's `axisOptions`.
    var deadZones: [Int] = Array(repeating: MacGameControl.defaultDeadZone, count: MacGameControl.axisCount)

    /// Per-canonical-axis inversion. True means the axis's
    /// multiplier is −1 (pushed into the core engine's
    /// `axisOptions`); false means +1. This is the DEVICE-level
    /// invert — it is separate from the mapping's per-action invert
    /// (Strafe/Advance/Turn in the Avatar mapping), which the core
    /// applies on top.
    var inverted: [Bool] = Array(repeating: false, count: MacGameControl.axisCount)

    /// The "Send GameControl Data to Server" preference (the
    /// core engine's `sendToServer`, default true). OFF means the
    /// controller still drives the local avatar (AgentUpdate
    /// flags) but no GameControlData ever goes to the simulator —
    /// scripts never see the input.
    var sendToServer: Bool = true

    /// Rumble on teleport (Games extension, Nov 30, 2026). The
    /// trigger is the adapter's `rumbleTeleport()` entry point,
    /// wired by the session cycle once the `teleportSession` flow
    /// observation lands (O-U55-5) — until then the toggle is
    /// armed and does nothing.
    var rumbleOnTeleport: Bool = true
    /// Rumble on IM arrival. Same wiring note as teleport: the
    /// entry point is `rumbleIm()`, the `chat` flow observation
    /// lands with the session cycle (O-U55-5).
    var rumbleOnIm: Bool = true
    /// Rumble on collision. Armed and default-on, but there is NO
    /// collision signal in the core yet — no session flow carries
    /// one — so this toggle does nothing until the core exposes
    /// one (O-U55-6). It is kept (not dropped) so the preference
    /// survives until the signal exists.
    var rumbleOnCollision: Bool = true

    /// The object UUID the Paddle 1 button sits on (and the pane's
    /// "Sit on object" button). Empty means no target: Paddle 1
    /// does nothing, and the pane's button is disabled. A UUID the
    /// shell cannot parse is ignored with an error in the pane —
    /// never sent to the session.
    var sitTargetUuid: String = ""

    static let viewerDefaults = MacGameControlSettings()

    /// The sensitivity clamp the UI enforces: the core's
    /// speed-factor range, so a typed value can never disagree
    /// with the mapping it mirrors.
    static let sensitivityRange: ClosedRange<Float> = 0.5...2.0
    /// The dead-zone clamp the UI enforces: the core's
    /// 0...MAX_DEAD_ZONE range.
    static let deadZoneRange: ClosedRange<Int> = 0...MacGameControl.maxDeadZone

    /// The shell's file format, line for line: the version header,
    /// then one `key=value` line per field, in a fixed order.
    func serialize() -> String {
        """
        # linkpoint-game-control-settings v1
        enabled=\(enabled)
        default_mode=\(defaultMode.rawValue)
        sensitivity=\(sensitivity)
        dead_zones=\(deadZones.map(String.init).joined(separator: ","))
        inverted=\(inverted.map(String.init).joined(separator: ","))
        send_to_server=\(sendToServer)
        rumble_on_teleport=\(rumbleOnTeleport)
        rumble_on_im=\(rumbleOnIm)
        rumble_on_collision=\(rumbleOnCollision)
        sit_target_uuid=\(sitTargetUuid)
        """
    }

    /// Parses the shell's file format with the core's tolerant
    /// rules (the MacroSettings precedent): blank lines, `#`
    /// comments and unknown keys are ignored; a missing or
    /// unparseable value fails safe to its default — `enabled`
    /// and `send_to_server` fail safe to true, the mode fails safe
    /// to Avatar, the sensitivity is clamped to 0.5...2.0, the
    /// dead zones are clamped to 0...16384 and padded to six
    /// entries with the default.
    static func parse(_ text: String) -> MacGameControlSettings {
        var out = viewerDefaults
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "enabled":
                if let b = Bool(value) { out.enabled = b }
            case "default_mode":
                if let raw = Int(value), let mode = MacGameControlMode(rawValue: raw), mode != .none {
                    out.defaultMode = mode
                }
            case "sensitivity":
                if let f = Float(value) { out.sensitivity = min(max(f, sensitivityRange.lowerBound), sensitivityRange.upperBound) }
            case "dead_zones":
                let parts = value.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
                if !parts.isEmpty {
                    var zones = Array(repeating: MacGameControl.defaultDeadZone, count: MacGameControl.axisCount)
                    for (i, v) in parts.prefix(MacGameControl.axisCount).enumerated() {
                        zones[i] = min(max(v, deadZoneRange.lowerBound), deadZoneRange.upperBound)
                    }
                    out.deadZones = zones
                }
            case "inverted":
                let parts = value.split(separator: ",").compactMap { Bool($0.trimmingCharacters(in: .whitespaces)) }
                if !parts.isEmpty {
                    var inv = Array(repeating: false, count: MacGameControl.axisCount)
                    for (i, v) in parts.prefix(MacGameControl.axisCount).enumerated() {
                        inv[i] = v
                    }
                    out.inverted = inv
                }
            case "send_to_server":
                if let b = Bool(value) { out.sendToServer = b }
            case "rumble_on_teleport":
                if let b = Bool(value) { out.rumbleOnTeleport = b }
            case "rumble_on_im":
                if let b = Bool(value) { out.rumbleOnIm = b }
            case "rumble_on_collision":
                if let b = Bool(value) { out.rumbleOnCollision = b }
            case "sit_target_uuid":
                out.sitTargetUuid = value
            default:
                continue
            }
        }
        return out
    }

    /// The per-axis options the adapter pushes into the core
    /// engine: multiplier −1 where inverted, the dead zone as
    /// stored, offset always 0 (the shell exposes no offset knob
    /// — the core's default; an offset control is a follow-up,
    /// not this chunk).
    func axisOptions() -> [MacGameControlAxisOptions] {
        (0..<MacGameControl.axisCount).map { i in
            MacGameControlAxisOptions(
                multiplier: inverted[i] ? -1 : 1,
                deadZone: deadZones[i],
                offset: 0)
        }
    }
}

// MARK: - Settings store (the TextModeSettingsStore precedent)

/// The per-account store for the game-controller settings. The
/// account follows the login (see `setAccount`); signed out it
/// holds the viewer defaults and writes nothing.
@MainActor
@Observable
final class MacGameControlSettingsStore {
    private(set) var settings: MacGameControlSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate controller settings.
    private(set) var account: String?

    /// The account's GameControl directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `settings` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    @ObservationIgnored private var directory: URL?

    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("game-control-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacGameControlSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's settings must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("game-control-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacGameControlSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter picks the new
    /// value up on the next apply (or the caller applies it right
    /// away — see `GameControlSettingsView`). With no account
    /// (signed out) the value still updates in memory but is not
    /// written anywhere — there is no account to file it under.
    func update(_ newValue: MacGameControlSettings) {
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
            .appendingPathComponent("GameControl")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own GameControl directory. Same sanitiser as
    /// the macro / text-mode settings — the stores must agree, so
    /// an account maps to the same directory name in all of them.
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
            MacLog.e("gamecontrol", "could not save game-control settings \(settingsURL.path)", error: error)
        }
    }
}

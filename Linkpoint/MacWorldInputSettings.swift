import Foundation
import Observation
import SwiftUI

// MARK: - Controls settings (mirror cycle 78) — macOS shell side
//
// The Android half (linkpoint-Android remote main `8c719052`
// "Merge pull request #17", 2026-12-02T22:05:34Z = 16:05:34 CST;
// branch commit `06b3d3e9032bb99af829a000a48a6d91159e1581`):
// `WorldInput.kt` (blob
// `1d19549a7ec5ef554c65e7877b96d4a39728cbba`, +156/−74 —
// `InputConfig` defaults + `serialize`, lines 135-141 and
// 185-200), `ControlsSettingsScreen.kt` (blob
// `94ebc2f4ec3e46bbee3996590eaf4f6ee4d9d186`, +196/−39).
// Full parity spec + Android surface table with file:line pins:
// `docs/WORLD-INPUT-A11Y-MACOS.md` (spec S16, S18; vectors
// V17, V18; traps T1, T3, T13).
//
// This file is the macOS translation of the Controls
// settings surface: the settings model (the trunk's
// `InputConfig` fields, with the trunk's defaults and
// ranges), the per-account store (the D56.5 pattern — the
// shell owns the file, the core owns the format, and here
// there is no core format yet, so the file is the shell's
// own key=value text in the GameControl precedent), and
// the Settings-window CONTROLS pane. The pane writes the
// store; the world view applies the values on attach (the
// LOD `applySettings` pattern) — until the world view
// lands, the settings persist only, and the pane says so.
// The key REMAPPING itself lives in the Accessibility
// pane's remap editor (`AccessibilityRemap.swift`); this
// pane owns the input-split toggles and the tuning, never
// a second binding table.
//
// macOS decisions (D-WC-* — full list in
// `docs/WORLD-INPUT-A11Y-MACOS.md`):
// - D-WC-1: defaults and ranges are the trunk's, verbatim
//   (WorldInput.kt:135-141; slider ranges from
//   ControlsSettingsScreen.kt: deadzone 0.04–0.40,
//   sensitivity 0.25–2.5×, turn speed 0.8–4.0 rad/s):
//   deadzone 0.15, sensitivity 1.0×, turn speed 2.1 rad/s,
//   invert X/Y off, keyboard/gamepad on.
// - D-WC-2: the pane follows spec S16 — toggles are
//   row-level switches with a spoken On/Off value
//   (ControlsSettingsScreen.kt:171-221, `role =
//   Role.Switch` + `stateDescription`); sliders expose
//   name + value and hide their decorative label text
//   (ControlsSettingsScreen.kt:250-306); every control
//   is at least 48 pt tall (the trunk's
//   `defaultMinSize(minHeight = 48.dp)`, trap T1's single
//   floor). On macOS the Switch is a native `Toggle`;
//   the spoken value is set explicitly so VoiceOver
//   announces it exactly as TalkBack does on Android.
// - D-WC-3: the two pointer-split options are macOS
//   settings, not trunk fields — `pointerCaptureOnWorldDrag`
//   (a world-owned mouse-down begins pointer capture,
//   D-WF-6) and `escapeReleasesPointerCapture` (Escape
//   releases an active capture, D-WF-5). Both default on.
//   The split RULE itself (HUD controls own their rects;
//   a displayed HUD takes all surface gestures, spec S9)
//   is not a toggle — the pane states it as a fact.
// - D-WC-4: the file format is the shell's own key=value
//   text (the GameControlSettings precedent). Keys are
//   snake_case; the trunk's keys (`deadzone`,
//   `sensitivity`, `turnSpeed`, `invertY`, `invertX`,
//   `kb`, `pad` — WorldInput.kt:190-196) map 1:1 and the
//   mapping is pinned in the doc. Parse is tolerant: a
//   missing or unparseable value fails safe to its
//   default; unknown keys are ignored.
// - D-WC-5: strafe is keyboard/gamepad-only on macOS
//   (spec trap T3 — the trunk's D-pad offers turn, not
//   strafe, and the old touch strafe is gone). The pane
//   does not present any on-screen control as a strafe
//   replacement; the footer names the gap honestly.

// MARK: - Settings model (WorldInput.kt:135-141, InputConfig)

/// The world-input settings as the macOS shell holds them:
/// the trunk's `InputConfig` fields (WorldInput.kt:135-141)
/// plus the two macOS pointer-split options (D-WC-3).
/// Send them to the world view through the focus
/// controller (`keyboardEnabled`, the pointer capture)
/// when it lands; never hand the shell's copy to a
/// session directly.
struct MacWorldInputSettings: Codable, Equatable {
    /// Whether keyboard input drives the world at all.
    /// OFF means no world key is consumed (spec V17) —
    /// the keyboard types into text fields and drives
    /// menus only; the mouse + gamepad stay live.
    var keyboardEnabled: Bool = true

    /// Whether gamepad input drives the world at all.
    /// OFF means the adapter feeds nothing from the
    /// controller (the trunk's `gamepadEnabled`,
    /// WorldInput.kt:553).
    var gamepadEnabled: Bool = true

    /// Stick dead zone, as a fraction (0.04–0.40, the
    /// trunk's slider range; default 0.15).
    var stickDeadzone: Float = 0.15

    /// Camera look sensitivity multiplier (0.25–2.5×,
    /// default 1.0×).
    var lookSensitivity: Float = 1.0

    /// Keyboard turn speed, radians per second
    /// (0.8–4.0, default 2.1).
    var turnSpeedRadPerSec: Float = 2.1

    /// Invert look left/right (default off).
    var invertLookX: Bool = false

    /// Invert look up/down (default off).
    var invertLookY: Bool = false

    /// A world-owned mouse-down begins pointer capture:
    /// the drag belongs to the world until mouse-up /
    /// Escape / window resigning key (D-WF-6). OFF means
    /// a drag is evaluated per event instead of captured
    /// — the world view never holds the pointer across a
    /// window-focus change. Default on.
    var pointerCaptureOnWorldDrag: Bool = true

    /// Escape releases an active world pointer capture
    /// (D-WF-5). OFF means Escape never touches the
    /// capture — only mouse-up or window-focus loss ends
    /// a drag. Default on.
    var escapeReleasesPointerCapture: Bool = true

    static let viewerDefaults = MacWorldInputSettings()

    static let deadzoneRange: ClosedRange<Float> = 0.04...0.40
    static let sensitivityRange: ClosedRange<Float> = 0.25...2.5
    static let turnSpeedRange: ClosedRange<Float> = 0.8...4.0

    /// The shell's file format, line for line: the version
    /// header, then one `key=value` line per field, in a
    /// fixed order. Trunk key mapping (D-WC-4):
    /// `deadzone` → `stick_deadzone`, `sensitivity` →
    /// `look_sensitivity`, `turnSpeed` →
    /// `turn_speed`, `invertY` → `invert_look_y`,
    /// `invertX` → `invert_look_x`, `kb` →
    /// `keyboard_enabled`, `pad` → `gamepad_enabled`.
    func serialize() -> String {
        """
        # linkpoint-world-input-settings v1
        keyboard_enabled=\(keyboardEnabled)
        gamepad_enabled=\(gamepadEnabled)
        stick_deadzone=\(stickDeadzone)
        look_sensitivity=\(lookSensitivity)
        turn_speed=\(turnSpeedRadPerSec)
        invert_look_x=\(invertLookX)
        invert_look_y=\(invertLookY)
        pointer_capture_on_world_drag=\(pointerCaptureOnWorldDrag)
        escape_releases_pointer_capture=\(escapeReleasesPointerCapture)
        """
    }

    /// Parses the shell's file format with the core's
    /// tolerant rules (the GameControlSettings precedent):
    /// blank lines, `#` comments and unknown keys are
    /// ignored; a missing or unparseable value fails safe
    /// to its default — the toggles fail safe to true,
    /// the dead zone / sensitivity / turn speed clamp to
    /// their ranges.
    static func parse(_ text: String) -> MacWorldInputSettings {
        var out = viewerDefaults
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "keyboard_enabled":
                if let b = Bool(value) { out.keyboardEnabled = b }
            case "gamepad_enabled":
                if let b = Bool(value) { out.gamepadEnabled = b }
            case "stick_deadzone":
                if let f = Float(value) {
                    out.stickDeadzone = min(max(f, deadzoneRange.lowerBound), deadzoneRange.upperBound)
                }
            case "look_sensitivity":
                if let f = Float(value) {
                    out.lookSensitivity = min(max(f, sensitivityRange.lowerBound), sensitivityRange.upperBound)
                }
            case "turn_speed":
                if let f = Float(value) {
                    out.turnSpeedRadPerSec = min(max(f, turnSpeedRange.lowerBound), turnSpeedRange.upperBound)
                }
            case "invert_look_x":
                if let b = Bool(value) { out.invertLookX = b }
            case "invert_look_y":
                if let b = Bool(value) { out.invertLookY = b }
            case "pointer_capture_on_world_drag":
                if let b = Bool(value) { out.pointerCaptureOnWorldDrag = b }
            case "escape_releases_pointer_capture":
                if let b = Bool(value) { out.escapeReleasesPointerCapture = b }
            default:
                continue
            }
        }
        return out
    }
}

// MARK: - Settings store (the GameControlSettingsStore precedent)

/// The per-account store for the world-input settings.
/// The account follows the login (see `setAccount`);
/// signed out it holds the viewer defaults and writes
/// nothing. Home:
/// `~/Library/Application Support/Linkpoint/WorldInput/<account>/world-input-settings.txt`
/// (the sandboxed container's Application Support —
/// allowed without an entitlement, the diagnostics
/// precedent).
@MainActor
@Observable
final class MacWorldInputSettingsStore {
    private(set) var settings: MacWorldInputSettings

    /// The account these settings belong to (full name) —
    /// the directory name, so two accounts on one Mac keep
    /// separate input settings.
    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var settingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("world-input-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.settings = MacWorldInputSettings.parse(text)
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the
    /// login changes): reloads that account's file, or the
    /// viewer defaults when it has none. A nil account
    /// clears back to the defaults — another account's
    /// settings must never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.settingsURL = directory?.appendingPathComponent("world-input-settings.txt")
        if let url = settingsURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            settings = MacWorldInputSettings.parse(text)
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window; the world view
    /// picks the new value up on the next apply (or the
    /// caller applies it right away — see
    /// `MacWorldInputSettingsView`). With no account
    /// (signed out) the value still updates in memory but
    /// is not written anywhere — there is no account to
    /// file it under.
    func update(_ newValue: MacWorldInputSettings) {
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
            .appendingPathComponent("WorldInput")
            .appendingPathComponent(MacAccessibilitySettingsStore.sanitizedAccount(account))
    }

    private func save() {
        guard let directory, let settingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try settings.serialize().write(
                to: settingsURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("worldinput", "could not save world-input settings \(settingsURL.path)", error: error)
        }
    }
}

// MARK: - Settings pane (ControlsSettingsScreen.kt, spec S16)

/// The Settings window's CONTROLS pane (mirror cycle 78):
/// the input-split toggles and the tuning, in macOS
/// parameters — keyboard-first tab order, per-account
/// persistence, every control at least 48 pt tall (spec
/// S16 / trap T1). The pane reads the app-level world
/// input store; its `onChange` is the session cycle's push
/// seam (the LOD `lodFactor` pattern): until the world
/// view exists the settings persist only, and the focus
/// controller picks them up on attach.
struct MacWorldInputSettingsView: View {
    var store: MacWorldInputSettingsStore
    var onChange: (MacWorldInputSettings) -> Void = { _ in }

    var body: some View {
        Form {
            Section("Keyboard & controller") {
                inputToggle(
                    title: "Hardware Keyboard",
                    subtitle: "World keys (WASD, arrows, E/C, F, Space) drive the avatar and camera.",
                    isOn: binding(\.keyboardEnabled),
                    label: "Hardware keyboard",
                    hint: "Off means no world key is consumed — the keyboard types into text fields and drives menus only.")
                inputToggle(
                    title: "Game Controller",
                    subtitle: "A connected controller drives the avatar and camera.",
                    isOn: binding(\.gamepadEnabled),
                    label: "Game controller",
                    hint: "Off means the controller feeds nothing — the keyboard and mouse stay the only inputs.")
            }

            Section("Sensitivity & axes") {
                inputSlider(
                    name: "Stick Deadzone",
                    value: binding(\.stickDeadzone),
                    range: MacWorldInputSettings.deadzoneRange,
                    valueText: "\(Int((store.settings.stickDeadzone * 100).rounded()))%",
                    label: "Stick deadzone",
                    hint: "The stick deflection ignored as noise, as a percentage.")
                inputSlider(
                    name: "Camera Look Sensitivity",
                    value: binding(\.lookSensitivity),
                    range: MacWorldInputSettings.sensitivityRange,
                    valueText: String(format: "%.2f×", store.settings.lookSensitivity),
                    label: "Camera look sensitivity",
                    hint: "How fast the camera turns for a given mouse or stick movement.")
                inputSlider(
                    name: "Keyboard Turn Speed",
                    value: binding(\.turnSpeedRadPerSec),
                    range: MacWorldInputSettings.turnSpeedRange,
                    valueText: String(format: "%.1f rad/s", store.settings.turnSpeedRadPerSec),
                    label: "Keyboard turn speed",
                    hint: "How fast the avatar turns while a turn key is held.")
                inputToggle(
                    title: "Invert Look Y (Pitch)",
                    subtitle: nil,
                    isOn: binding(\.invertLookY),
                    label: "Invert look Y",
                    hint: "Reverses the up/down look direction.")
                inputToggle(
                    title: "Invert Look X (Yaw)",
                    subtitle: nil,
                    isOn: binding(\.invertLookX),
                    label: "Invert look X",
                    hint: "Reverses the left/right look direction.")
            }

            Section("Pointer split") {
                inputToggle(
                    title: "Capture Pointer on World Drag",
                    subtitle: "A drag that starts on the world keeps the pointer until mouse-up.",
                    isOn: binding(\.pointerCaptureOnWorldDrag),
                    label: "Capture pointer on world drag",
                    hint: "Off means a drag is evaluated per event instead of captured.")
                inputToggle(
                    title: "Escape Releases Pointer Capture",
                    subtitle: "Escape ends an active world drag.",
                    isOn: binding(\.escapeReleasesPointerCapture),
                    label: "Escape releases pointer capture",
                    hint: "Off means only mouse-up or losing window focus ends a drag.")
                Text("HUD controls always own their own rectangles: a click on a HUD button never reaches the world. While a HUD is displayed, surface gestures address the HUD (tap touches it, drag pans it); the world-view chunk must keep a visible HUD-hide affordance so the world stays reachable.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset controls to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange(store.settings)
                }
                .frame(minHeight: 48)
                .accessibilityHint("Restores the viewer defaults: keyboard and controller on, deadzone 15%, sensitivity 1.00×, turn speed 2.1 rad/s, no inversion, pointer capture on.")
            } footer: {
                Text("Key bindings live in the Accessibility pane's remap editor, not here — this pane owns the input split and the tuning only. Strafe is keyboard and controller only: no on-screen strafe control exists yet (the trunk's D-pad offers turn, not strafe). Tab is never a world key on macOS — it always moves focus. The settings persist now; the world view applies them when it lands.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    /// A row-level switch (spec S16): the whole row is the
    /// toggle, the spoken value is "On"/"Off" exactly as
    /// TalkBack announces the trunk's `stateDescription`.
    private func inputToggle(
        title: String, subtitle: String?,
        isOn: Binding<Bool>, label: String, hint: String
    ) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .toggleStyle(.switch)
        .frame(minHeight: 48)
        .accessibilityLabel(label)
        .accessibilityValue(isOn.wrappedValue ? "On" : "Off")
        .accessibilityHint(hint)
    }

    /// A slider with a spoken name + value (spec S16): the
    /// decorative label text is hidden from VoiceOver (the
    /// trunk's `clearAndSetSemantics {}`) and the slider
    /// itself carries the name and the formatted value.
    private func inputSlider(
        name: String, value: Binding<Float>, range: ClosedRange<Float>,
        valueText: String, label: String, hint: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(name): \(valueText)")
                .font(.callout)
                .accessibilityHidden(true)
            Slider(value: value, in: range)
                .frame(minHeight: 48)
                .accessibilityLabel(label)
                .accessibilityValue(valueText)
                .accessibilityHint(hint)
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<MacWorldInputSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange(next)
            }
        )
    }
}

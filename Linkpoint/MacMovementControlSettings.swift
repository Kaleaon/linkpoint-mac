import Foundation
import Observation
import SwiftUI

// MARK: - Movement control settings (mirror cycle 338) — macOS shell side
//
// The Android half (Linkpoint-Android remote main `d7557524`,
// feature commit `a60b1d1c`): `data/Prefs.kt` (blob
// `10a46f9e9f8f4fd48556c54624927d67a1461fd9`) —
// `movementControlStyle` under key
// `movement_control_style`, `joystickHorizontalMode`
// under key `joystick_horizontal_mode`, each stored as
// the enum name and read back through `fromKey`
// (null / unknown → default). The enums themselves live
// in `MacVirtualJoystick.swift`.
//
// macOS decisions (D-JOY-* — full list in
// `docs/MIRROR-CYCLE-338.md`):
// - D-JOY-7: persistence is UserDefaults, per account:
//   the trunk's keys with a `_<sanitized-account>`
//   suffix (`movement_control_style_<account>`,
//   `joystick_horizontal_mode_<account>`), following the
//   trunk's own per-account key pattern
//   (`ao_profile_<sanitized>`). This DIVERGES from the
//   trunk, which stores these two prefs globally —
//   macOS keeps per-account settings (the Controls /
//   GameControl file-store precedent), so two residents
//   on one Mac keep separate movement prefs. Signed out
//   the store holds the viewer defaults and writes
//   nothing (the file-store precedent's rule, applied
//   to UserDefaults). UserDefaults in the App Sandbox
//   is container-scoped and needs no entitlement.
// - D-JOY-8: the pane is a Settings-window tab
//   ("Movement", after "Controls"): two radio pickers
//   (control style; horizontal mode, enabled only for
//   the joystick style), a live joystick preview that
//   resolves drags and shows the state read-out, and a
//   reset button. Keyboard-first: the pickers are
//   native controls with automatic Tab order; Return
//   activates the focused control and Escape closes the
//   Settings window by standard macOS behaviour — no
//   custom key handling. Every row is at least 48 pt
//   tall (spec S16 / trap T1, the Controls pane's
//   floor).

// MARK: - Per-account store (D-JOY-7)

/// The per-account store for the movement control
/// preferences. The account follows the login (see
/// `setAccount`); signed out it holds the viewer
/// defaults and writes nothing. Home: UserDefaults,
/// keys `movement_control_style_<account>` /
/// `joystick_horizontal_mode_<account>` (the trunk's
/// base keys + the sanitized account, D-JOY-7).
@MainActor
@Observable
final class MacMovementControlStore {
    private(set) var movementControlStyle: MacMovementControlStyle
    private(set) var joystickHorizontalMode: MacJoystickHorizontalMode

    /// The account these prefs belong to (full name) —
    /// the key suffix, so two accounts on one Mac keep
    /// separate movement prefs.
    private(set) var account: String?

    @ObservationIgnored private var defaults: UserDefaults

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        self.movementControlStyle = Self.loadStyle(account: account, defaults: defaults)
        self.joystickHorizontalMode = Self.loadMode(account: account, defaults: defaults)
    }

    /// Point the store at another account (called when
    /// the login changes): reloads that account's prefs,
    /// or the viewer defaults when it has none. A nil
    /// account clears back to the defaults — another
    /// account's prefs must never leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        movementControlStyle = Self.loadStyle(account: account, defaults: defaults)
        joystickHorizontalMode = Self.loadMode(account: account, defaults: defaults)
    }

    /// Replace the control style and persist it
    /// immediately. With no account (signed out) the
    /// value still updates in memory but is not written
    /// anywhere — there is no account to file it under.
    func updateStyle(_ style: MacMovementControlStyle) {
        guard style != movementControlStyle else { return }
        movementControlStyle = style
        save()
    }

    /// Replace the horizontal mode and persist it
    /// immediately (same signed-out rule as
    /// `updateStyle`).
    func updateMode(_ mode: MacJoystickHorizontalMode) {
        guard mode != joystickHorizontalMode else { return }
        joystickHorizontalMode = mode
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        movementControlStyle = .viewerDefault
        joystickHorizontalMode = .viewerDefault
        save()
    }

    /// The UserDefaults key for a base key + account.
    /// Nil account → nil (no persistence, D-JOY-7).
    static func key(_ base: String, account: String?) -> String? {
        guard let account else { return nil }
        return "\(base)_\(MacAccessibilitySettingsStore.sanitizedAccount(account))"
    }

    private static func loadStyle(account: String?, defaults: UserDefaults) -> MacMovementControlStyle {
        guard let key = key("movement_control_style", account: account) else {
            return .viewerDefault
        }
        return MacMovementControlStyle.fromKey(defaults.string(forKey: key))
    }

    private static func loadMode(account: String?, defaults: UserDefaults) -> MacJoystickHorizontalMode {
        guard let key = key("joystick_horizontal_mode", account: account) else {
            return .viewerDefault
        }
        return MacJoystickHorizontalMode.fromKey(defaults.string(forKey: key))
    }

    private func save() {
        guard
            let styleKey = Self.key("movement_control_style", account: account),
            let modeKey = Self.key("joystick_horizontal_mode", account: account)
        else { return }
        defaults.set(movementControlStyle.rawValue, forKey: styleKey)
        defaults.set(joystickHorizontalMode.rawValue, forKey: modeKey)
    }
}

// MARK: - Settings pane (D-JOY-8)

/// The Settings window's MOVEMENT pane (mirror cycle
/// 338): the movement control style picker, the
/// joystick horizontal-mode picker, and a live joystick
/// preview that resolves drags through
/// `MacVirtualJoystickMath` and shows the resolved
/// state. Keyboard-first Tab order (native controls),
/// per-account persistence. The preview resolves only
/// — no world view exists yet to feed, and no session
/// is attached here (D-JOY-6).
struct MacMovementControlSettingsView: View {
    var store: MacMovementControlStore
    /// The resolved palette tokens for the preview.
    var theme: MacResolvedTheme

    @State private var previewState: MacJoystickState = .neutral

    var body: some View {
        Form {
            Section("Movement control") {
                Picker("Control style", selection: Binding(
                    get: { store.movementControlStyle },
                    set: { store.updateStyle($0) }
                )) {
                    ForEach(MacMovementControlStyle.allCases, id: \.self) { style in
                        Text(style.label).tag(style)
                    }
                }
                .pickerStyle(.radioGroup)
                .frame(minHeight: 48)
                .accessibilityLabel("Movement control style")
                .accessibilityHint("D-Pad is the on-screen directional pad; Touch Joystick is the on-screen virtual thumbstick.")

                Picker("Joystick horizontal", selection: Binding(
                    get: { store.joystickHorizontalMode },
                    set: { store.updateMode($0) }
                )) {
                    ForEach(MacJoystickHorizontalMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.radioGroup)
                .frame(minHeight: 48)
                .disabled(store.movementControlStyle != .joystick)
                .accessibilityLabel("Joystick horizontal mode")
                .accessibilityHint("Turn Left / Right steers with the horizontal drag; Strafe Left / Right sidesteps with it.")
            }

            Section("Joystick preview") {
                HStack(alignment: .top, spacing: 16) {
                    MacVirtualJoystickView(
                        horizontalMode: store.joystickHorizontalMode,
                        theme: theme,
                        onStateChanged: { state in
                            previewState = state
                        })
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stateReadout)
                            .font(.callout)
                            .accessibilityLabel("Joystick state: \(stateReadout)")
                        Text("Drag the stick: up walks forward, down walks back. \(store.joystickHorizontalMode == .turn ? "Sideways turns the avatar." : "Sideways strafes the avatar.") Push past the inner ring to run — the ring lights up at the run detent.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 136)
            } footer: {
                Text("The preview resolves drags only. Keyboard movement (WASD / arrows) already drives the avatar through the world focus controller; the on-screen joystick feeds the session through the game-control channel once the world view lands — the run ring shows at 0.82 deflection, the wire runs past 0.90.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset movement to viewer defaults") {
                    store.resetToViewerDefaults()
                }
                .frame(minHeight: 48)
                .accessibilityHint("Restores the viewer defaults: D-Pad control style, Turn horizontal mode.")
            } footer: {
                Text("Movement prefs are per account. The joystick is a pointer-drag control — drag with the mouse; there is no touch haptic on macOS. Tab moves focus between controls, Return activates the focused control, Escape closes Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var stateReadout: String {
        if !previewState.active {
            return "Released — neutral."
        }
        var parts: [String] = []
        switch previewState.forwardDir {
        case 1: parts.append("Forward")
        case -1: parts.append("Back")
        default: break
        }
        switch previewState.strafeDir {
        case 1: parts.append("Strafe left")
        case -1: parts.append("Strafe right")
        default: break
        }
        if previewState.turnRate > 0 {
            parts.append(String(format: "Turn left %.2f", previewState.turnRate))
        } else if previewState.turnRate < 0 {
            parts.append(String(format: "Turn right %.2f", -previewState.turnRate))
        }
        if previewState.runDetent {
            parts.append("RUN")
        }
        if parts.isEmpty {
            return "Held — inside the dead zone."
        }
        return parts.joined(separator: " · ") + "."
    }
}

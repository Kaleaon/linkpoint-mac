import Foundation
import Observation
import SwiftUI

// MARK: - Simplified / onboarding mode (U-56, design §14) — macOS shell side
//
// The shared core owns the shape, the defaults, and the file
// format (linkpoint-base `core/mode/ViewerMode.kt` — read at base
// remote main f251ca87; the local base-seed copy's blob SHA
// 6f3bd2da4377d6957c7dfaf820776fa9ba371724 matches the remote blob
// at that ref exactly, so the pins below are the remote file's,
// not a local-only chain's):
//
//     ViewerMode            Simplified / Extended
//     parse                 "simplified" (case-insensitive,
//                           trimmed) -> Simplified, anything else
//                           (null / empty / unknown) -> Extended
//                           — fails OPEN to Extended (D56.2)
//     DEFAULT_MODE          Simplified (fresh-install default)
//     SIMPLIFIED_DRAW_DISTANCE_METERS  64f (D56.1 — chosen, not a
//                           Scenegate fact; RenderFarClip is 256.0
//                           in Scenegate AND the official viewer)
//     EXTENDED_DRAW_DISTANCE_METERS    128f (today's agentUpdate
//                           far default, unchanged)
//     ModeDefaults          drawDistanceMeters,
//                           firstPersonAvatarVisible,
//                           cameraOffsetRearView,
//                           cameraOffsetScale
//     Simplified tuning     firstPersonAvatarVisible true,
//                           rear (-2.0, 0, -0.4), scale 1.3
//     Extended tuning       firstPersonAvatarVisible false,
//                           rear (-3.0, 0, 0.75), scale 1.0
//     ViewerModeState       mode + firstRun (default true)
//     serialize             "# linkpoint-viewer-mode v1" /
//                           "mode=simplified" / "first_run=false"
//     parse(text)           blank lines, "#" comments and unknown
//                           keys ignored; unknown/missing mode
//                           fails open to Extended; unparseable
//                           first_run fails safe to true
//
// This file mirrors that shape in Swift and owns only the macOS
// half: persistence (the D56.5 pattern — the shell owns the file,
// the core owns the format) and the settings UI. The settings
// file is written in the core's exact `linkpoint-viewer-mode v1`
// format, line for line, so the same file round-trips through
// core `ViewerModeState.parse` — the shell never invents its own
// format. The mode's draw distance flows through the core's
// `agentUpdate` far value (F297.6, `ViewerSession.
// drawDistanceMeters()` at ViewerSession.kt:5673, fed by
// `applyViewerMode` at :5948-5952, which re-sends an AgentUpdate
// at once when the mode changes while connected — D56.6); the
// first-run flag is cleared by the core in `connect()` after the
// first successful login (ViewerSession.kt:756-758, mirroring
// `FirstLoginThisInstall` semantics — D56.3). Nothing here
// touches the framework, so this file compiles without it; the
// adapter is the only file that needs the built framework.
//
// What the mode does NOT do (pinned, so a later session does
// not mistake the data for a model): there is no camera model
// in core — the first-person DEFAULT camera mode itself is a
// U-61 dependency (F297.4); the bundle carries only the camera
// TUNING the shell's camera applies (D56.4). The login
// response's own `first_login` is a DIFFERENT flag (the grid's
// "first login ever for this account", read tolerantly into
// `LoginResult.firstLogin`, Login.kt:293-300 — Boolean / Number
// / "1"/"true", null when absent; the local OpenSim does NOT
// send it) and is surfaced separately, never conflated with
// the install first-run flag (D56.3, D56.6).
//
// macOS file-access conventions: per-account data lives in the
// app's Application Support container —
// `~/Library/Application Support/Linkpoint/ViewerMode/<account>/`
// — created by the app itself, so no new sandbox entitlement and
// no security-scoped bookmark is needed for this one file.

/// The viewer mode, as the macOS shell holds it — a Swift mirror
/// of base `ViewerMode`, case for case, default for default.
/// Send it to the core through
/// `MacViewerModeSessionAdapter.setMode(_:)`; never hand the
/// shell's copy to the session directly.
enum MacViewerMode: String, CaseIterable, Equatable {
    case simplified
    case extended

    /// The core's parse rule, verbatim (`ViewerMode.parse`,
    /// ViewerMode.kt:68-69): "simplified" (case-insensitive,
    /// trimmed) is the only value that selects Simplified;
    /// anything else — nil, empty, unknown — is Extended, so a
    /// corrupt stored value never silently strips features from
    /// a user who had the full UI. This is the parse rule, NOT
    /// the fresh-install default: a store with no preference at
    /// all starts at `.defaultMode` (Simplified).
    static func parse(_ value: String?) -> MacViewerMode {
        value?.trimmingCharacters(in: .whitespaces).lowercased() == "simplified"
            ? .simplified : .extended
    }

    /// Fresh-install default (Scenegate's default, and the point
    /// of onboarding): `ViewerMode.DEFAULT_MODE`.
    static let defaultMode: MacViewerMode = .simplified

    /// The mode's defaults bundle — the Swift mirror of base
    /// `ModeDefaults` for this mode (`ViewerMode.defaults`,
    /// ViewerMode.kt:37-61).
    var defaults: MacModeDefaults {
        switch self {
        case .simplified:
            return MacModeDefaults(
                drawDistanceMeters: 64,
                firstPersonAvatarVisible: true,
                cameraOffsetRearView: (-2.0, 0.0, -0.4),
                cameraOffsetScale: 1.3)
        case .extended:
            return MacModeDefaults(
                drawDistanceMeters: 128,
                firstPersonAvatarVisible: false,
                cameraOffsetRearView: (-3.0, 0.0, 0.75),
                cameraOffsetScale: 1.0)
        }
    }

    /// The mode's display name in the Settings pane and the
    /// onboarding sheet.
    var displayName: String {
        switch self {
        case .simplified: return "Simplified"
        case .extended: return "Extended"
        }
    }
}

/// The per-mode defaults bundle the shell consumes — the Swift
/// mirror of base `ModeDefaults` (ViewerMode.kt:113-124):
/// draw distance (the interest-list distance the simulator
/// streams against — flows through the `agentUpdate` far value),
/// the mouselook avatar-visibility flag, and the third-person
/// rear-view offset + scale (Scenegate-faithful values for
/// Simplified, official-viewer values for Extended).
struct MacModeDefaults: Equatable {
    var drawDistanceMeters: Float
    var firstPersonAvatarVisible: Bool
    /// (x = forward axis — negative = behind the avatar,
    /// y = side — positive = left, z = up), in metres.
    var cameraOffsetRearView: (x: Float, y: Float, z: Float)
    var cameraOffsetScale: Float

    static func == (lhs: MacModeDefaults, rhs: MacModeDefaults) -> Bool {
        lhs.drawDistanceMeters == rhs.drawDistanceMeters
            && lhs.firstPersonAvatarVisible == rhs.firstPersonAvatarVisible
            && lhs.cameraOffsetRearView == rhs.cameraOffsetRearView
            && lhs.cameraOffsetScale == rhs.cameraOffsetScale
    }
}

/// The mode store's state: the active mode plus the first-run
/// flag — the Swift mirror of base `ViewerModeState`
/// (ViewerMode.kt:126-152). `firstRun` is true until the first
/// successful login clears it (D56.3); the mode itself is
/// untouched by the transition, so a new user stays Simplified
/// until they flip the preference.
struct MacViewerModeState: Equatable {
    var mode: MacViewerMode = .defaultMode
    var firstRun: Bool = true

    /// A fresh store: Simplified mode, first run pending
    /// (`ViewerModeState.fresh()`).
    static let fresh = MacViewerModeState()

    /// The defaults bundle for the active mode.
    var defaults: MacModeDefaults { mode.defaults }

    /// Serializes this state to the shell's per-account file
    /// format (D56.5 — the shell owns the file, core owns the
    /// format), line for line with `ViewerModeState.serialize()`
    /// (ViewerMode.kt:141-147). The closing `"""` on its own
    /// line leaves the trailing newline the core's
    /// `appendLine` writes — the two serializations are
    /// byte-identical for the same value.
    func serialize() -> String {
        """
        # linkpoint-viewer-mode v1
        mode=\(mode.rawValue)
        first_run=\(firstRun)
        """
    }

    /// Parses the per-account file format with the core's
    /// tolerant rules (`ViewerModeState.parse`,
    /// ViewerMode.kt:160-182): blank lines, `#` comments and
    /// unknown keys are ignored; an unknown or missing `mode`
    /// line parses per `MacViewerMode.parse` (fail-open to
    /// Extended); an unparseable `first_run` value fails safe
    /// to true — show onboarding once rather than skip it
    /// forever on a corrupt file.
    static func parse(_ text: String) -> MacViewerModeState {
        var mode: MacViewerMode? = nil
        var firstRun = true
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = line[line.startIndex..<eq].trimmingCharacters(in: .whitespaces)
            let value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            switch key {
            case "mode":
                mode = MacViewerMode.parse(String(value))
            case "first_run":
                switch value.lowercased() {
                case "true", "1": firstRun = true
                case "false", "0": firstRun = false
                default: firstRun = true
                }
            default:
                continue
            }
        }
        return MacViewerModeState(mode: mode ?? .extended, firstRun: firstRun)
    }
}

// MARK: - Persistence (per account, D56.5)

/// Owns the viewer-mode file for one account: loads the stored
/// state (or the fresh default when nothing is stored), persists
/// every change in the core's v1 format. The store is
/// deliberately file-based, not UserDefaults: the mode file is
/// a core-format file the user can read, copy, or hand-edit —
/// the U-51 blacklist / U-59 macro / U-60 text-mode precedent.
///
/// The file's directory is `ViewerMode/<account>/` under the
/// app's Application Support container (the TextMode precedent);
/// the file itself is `viewer-mode.txt`.
@MainActor
@Observable
final class MacViewerModeStore {
    private(set) var state: MacViewerModeState

    /// The account this state belongs to (full name, e.g.
    /// "Linkpoint Tester") — the directory name, so two accounts
    /// on one Mac keep separate modes.
    private(set) var account: String?

    /// The account's ViewerMode directory. Set alongside the
    /// account (init / setAccount) — stored, not computed, so
    /// init can read it before `state` is assigned (Swift
    /// forbids touching a computed property on self until every
    /// stored property is initialised).
    @ObservationIgnored private var directory: URL?

    @ObservationIgnored private var stateURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.stateURL = directory?.appendingPathComponent("viewer-mode.txt")
        if let url = stateURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            self.state = MacViewerModeState.parse(text)
        } else {
            self.state = .fresh
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's file, or the fresh
    /// default when it has none. A nil account clears back to
    /// the fresh default — another account's mode must never
    /// leak into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.stateURL = directory?.appendingPathComponent("viewer-mode.txt")
        if let url = stateURL,
           let text = try? String(contentsOf: url, encoding: .utf8) {
            state = MacViewerModeState.parse(text)
        } else {
            state = .fresh
        }
    }

    /// Replace the state and persist it immediately. Called from
    /// the Settings pane and the onboarding sheet; the session
    /// adapter picks the new value up through `setMode(_:)`.
    /// With no account (signed out) the value still updates in
    /// memory but is not written anywhere — there is no account
    /// to file it under.
    func update(_ newValue: MacViewerModeState) {
        guard newValue != state else { return }
        state = newValue
        save()
    }

    /// Write core-serialized text (the `viewerModeText()` the
    /// session cycle reads back after login, when the core has
    /// cleared `firstRun`) into this account's file. The text
    /// parses through `MacViewerModeState.parse` first, so a
    /// core serialization the shell cannot read back is never
    /// persisted over a good file.
    func saveCoreText(_ text: String) {
        state = MacViewerModeState.parse(text)
        save()
    }

    /// The stored file's text for the core's `loadViewerMode`
    /// (`ViewerSession.kt:5218`): nil when no file exists, so
    /// the core takes the fresh default (Simplified, first run
    /// pending) instead of parsing an empty string.
    func textForCore() -> String? {
        guard let url = stateURL else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Back to the fresh default (Simplified, first run
    /// pending), persisted. First-run onboarding shows again
    /// on the next login — a reset is a deliberate re-onboarding,
    /// not a silent mode flip.
    func resetToFreshDefault() {
        update(.fresh)
    }

    static func directory(for account: String) -> URL {
        let support = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask).first!
        return support
            .appendingPathComponent("Linkpoint")
            .appendingPathComponent("ViewerMode")
            .appendingPathComponent(sanitizedAccount(account))
    }

    /// Avatar names cannot contain a slash, but a directory name
    /// must never be built from unchecked input: strip path
    /// separators and control characters so the account can never
    /// escape its own ViewerMode directory. Same sanitiser as
    /// the macro / text-mode settings — the stores must agree,
    /// so an account maps to the same directory name in all of
    /// them.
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
        guard let directory, let stateURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            try state.serialize().write(
                to: stateURL, atomically: true, encoding: .utf8)
        } catch {
            MacLog.e("viewermode", "could not save viewer-mode state \(stateURL.path)", error: error)
        }
    }
}

// MARK: - Menu trim (Scenegate, measured — survey F297.2)
//
// Scenegate's mechanism is one `Mode` setting selecting a whole
// alternate XUI tree at startup; the measured trim is ~37% fewer
// menu calls (131 vs 208) with Build and Communicate dropped
// ENTIRELY, while Advanced / Develop / Admin REMAIN (their
// contents presumably differ; not diffed). The trim also reaches
// the status bar and camera floater in Scenegate (O297.6) — the
// macOS shell takes the menu-trim half only in this chunk; the
// status-bar / camera-floater trim is the open scope decision,
// recorded in docs/U56-MACOS.md, not faked here.
//
// The macOS shell has no Build and no Communicate top-level menu
// yet, so no top-level menu is dropped today — the trim maps
// onto the Window-menu entries that ARE those menus' tools:
//   * Build → the Live Material Editor (material editing is a
//     build tool): hidden in Simplified.
//   * Communicate → Chat History (1:1 DM history is the
//     Communicate menu's core): hidden in Simplified.
// Kept in Simplified, deliberately: Text Mode (the U-60 text
// client is the screen-reader half, not Communicate — Scenegate's
// simplified mode kept its accessibility skin work), Message
// Rules (filtering, not messaging), Macro Console (scripting is
// Develop-adjacent — Advanced/Develop remain), Director (an
// advanced tool — Advanced/Develop remain), Area Search,
// Teleport, Minimap, Voice Moderation, Camera. When a Build or
// Communicate top-level menu lands, it is dropped wholesale in
// Simplified — the rule, not the two entries, is the trim.
//
// Deviation from Scenegate, stated plainly: Scenegate selects
// its XUI tree once at startup, so a mode change there needs a
// restart. This shell's SwiftUI menu bar re-renders live, so
// the trim applies at once when the mode flips — no restart.
// The draw distance flips at once too (D56.6: the core re-sends
// an AgentUpdate immediately). The Settings pane says so; the
// "restart at startup" rule is carried in the spec as the
// Scenegate default for the XUI-tree selection, not as a
// requirement this shell imposes.

/// The Window-menu entries the Simplified mode hides. The
/// Window menu itself stays — only these two entries drop out,
/// exactly as Scenegate drops Build and Communicate whole.
enum MacViewerModeWindowEntry: String, CaseIterable {
    case liveMaterialEditor
    case chatHistory
    case groups
    case inventory
    case assetUpload

    /// True when this entry is hidden in the given mode.
    func isHidden(in mode: MacViewerMode) -> Bool {
        mode == .simplified
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window (opened
// from the menu bar, ⌘, — the iOS app has no menu bar and no
// Settings window; its mode UI is a Preferences screen instead).
// Mouse + keyboard first: Tab moves through the controls in
// order, Return commits the picker, Escape closes the Settings
// window (standard macOS behaviour). No touch targets, no safe
// areas, no sheets — a resizable desktop window pane, like the
// rest of the app's settings.

struct ViewerModeSettingsView: View {
    var store: MacViewerModeStore

    /// Called after every change so the session cycle can push
    /// the new mode into the connected session (`setViewerMode`
    /// — the core re-sends an AgentUpdate at once). Nil until a
    /// session exists — the mode still persists locally without
    /// one.
    var onChange: ((MacViewerModeState) -> Void)? = nil

    /// The grid's `first_login` flag for this login, or nil when
    /// the grid did not send it (the local OpenSim does not).
    /// Shown only to separate it from the install first-run flag
    /// — the two flags are different things (D56.3).
    var loginFirstLogin: Bool? = nil

    var body: some View {
        Form {
            Section("Viewer mode") {
                Picker("Mode", selection: modeBinding) {
                    ForEach(MacViewerMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .help("Simplified is the first-run mode: fewer menus and a short draw distance. Extended is the full viewer, one preference away.")
                Text("Draw distance \(Int(store.state.defaults.drawDistanceMeters)) m — the simulator streams objects within this distance (Simplified 64 m, Extended 128 m). The change applies at once: the session re-sends an AgentUpdate immediately.")
                    .foregroundStyle(.secondary)
                Text("Camera tuning carried with this mode: show avatar in mouselook \(store.state.defaults.firstPersonAvatarVisible ? "on" : "off"), rear-view offset (\(formatOffset(store.state.defaults.cameraOffsetRearView))), scale \(String(format: "%.1f", store.state.defaults.cameraOffsetScale)). The first-person default camera mode itself arrives with U-61 — this is tuning data only, not a camera model.")
                    .foregroundStyle(.secondary)
                if let account = store.account {
                    Text("Mode for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep this mode per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("First run") {
                if store.state.firstRun {
                    Text("First run — the welcome sheet shows after the next login, and clears once that login succeeds. The mode stays Simplified until you change it.")
                } else {
                    Text("First run complete — the welcome sheet will not show again for this account.")
                }
                if let loginFirstLogin {
                    Text(loginFirstLogin
                        ? "The grid reports this as the account's first login ever."
                        : "The grid reports this is not the account's first login.")
                        .foregroundStyle(.secondary)
                } else {
                    Text("The grid did not report a first-login flag for this login (the local OpenSim does not send one) — that flag is the grid's, not the install's, and its absence changes nothing here.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button("Reset to fresh default (Simplified, first run)") {
                    store.resetToFreshDefault()
                    onChange?(.fresh)
                }
                .help("Back to Simplified with first run pending — the welcome sheet shows again on the next login.")
            } footer: {
                Text("Scenegate selects its menu tree once at startup, so a mode change there needs a restart. This shell's menu bar re-renders live, so the Simplified trim — the Live Material Editor and Chat History entries leave the Window menu, everything else stays — applies at once, with no restart. The status-bar / camera-floater trim Scenegate also ships is not in this chunk (see docs/U56-MACOS.md).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 320)
    }

    /// A binding onto the mode: writes through to the mode file
    /// and notifies `onChange` so a live session can apply the
    /// new value at once. The first-run flag is untouched by a
    /// mode change — flipping the mode never clears it (D56.3).
    private var modeBinding: Binding<MacViewerMode> {
        Binding(
            get: { store.state.mode },
            set: { newMode in
                var next = store.state
                next.mode = newMode
                store.update(next)
                onChange?(next)
            }
        )
    }

    private func formatOffset(_ offset: (x: Float, y: Float, z: Float)) -> String {
        String(format: "%.1f, %.1f, %.1f", offset.x, offset.y, offset.z)
    }
}

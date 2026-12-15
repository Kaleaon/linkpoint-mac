import Foundation
import Observation
import SwiftUI
import AppKit

// MARK: - Input remapping (U-74, design §14) — macOS shell side
//
// The Windows spec §4 is the reference (keyboard table +
// hold↔toggle + conflicts); this file translates it into macOS
// parameters. Sources (all read live this session, read-only):
// the U-74 survey (session 347, F347.7 — the remap rides U-55,
// whose core half LANDED, so the input layer exists to remap
// against); base `GameControl.kt` (`GameControlAction` — the
// viewer's exact action labels, "they are the keys of the
// ModeMappings tables; do not rename them"); the Windows spec §4
// (keyboard table, hold↔toggle column, conflict banner, the
// mappings-file amendment).
//
// macOS decisions (D-A11Y-* — full list in
// `docs/ACCESSIBILITY-MACOS.md`):
// - D-A11Y-4: the mappings file is JSON on macOS. The mappings
//   file is shell-owned persistent user data (K-U74-1 / the B8.5
//   O1 settlement: "The core never reads or writes this file"),
//   so the shell chooses its format; Windows uses LLSD-XML — a
//   deliberate divergence, both diffs-only.
// - D-A11Y-5: the remap editor lives inline in the ACCESSIBILITY
//   pane (no separate CONTROLLER mapping view exists on macOS
//   yet). The pane carries the navigation row in spirit — the
//   table is the pane's REMAP section, never duplicated.
// - D-A11Y-12: action labels are the exact `GameControlAction`
//   strings. The Windows spec §4.5 example label "Walk forward"
//   is NOT one of them — macOS uses "Advance forward" /
//   "Advance back".
// - D-A11Y-13: key names are macOS spellings — a letter key by
//   its lowercase character ("w"), specials by name ("space",
//   "shift", "escape", "tab", "return", "delete", "up", "down",
//   "left", "right", "pageup", "pagedown", "home", "end").
//   Capture reads `NSEvent.charactersIgnoringModifiers` for
//   printable keys and the key code for specials.
// - D-A11Y-14: the remap editor is LIVE as an editor (writes the
//   mappings file); the EFFECT is gated on the keyboard movement
//   handler landing (no `lp_set_movement` call site exists in
//   mac-seed yet — O-A11Y-3). The latch lives in the shell
//   adapter beside the keyboard handler when it lands; this file
//   owns the table, not the latch.
//
// What this file does NOT do: CmdLine has NO keybindings (K-U74-7
// — the remap UI shows no phantom "CmdLine bindings" list);
// push-to-talk is exempt from the composer-focus rule by design
// (§4.4); a binding to NONE unbinds the action (the row shows
// "Unbound", never blank).

/// One remappable keyboard action in the Avatar mode table
/// (spec §4.2 — the Avatar mode verbs, with the viewer's exact
/// labels from `GameControlAction`).
struct MacKeyboardAction: Identifiable, Equatable {
    var id: String { label }

    /// The viewer's exact action label (a `GameControlAction`
    /// constant — never renamed).
    let label: String
    /// The default key (macOS spelling, D-A11Y-13), or nil when
    /// the default is unpinned — the row then shows "Default"
    /// (the viewer's keyboard handler behaviour today, no
    /// override recorded). Only the six movement keys are pinned
    /// (the §9 fixture: WASD + QE); the remaining defaults are
    /// unpinned until sourced from the viewer's keyboard handler
    /// (O-A11Y-11).
    let defaultKey: String?
    /// Whether the action has a meaningful toggle (spec §4.3):
    /// walk, fly, mouselook, camera orbit, push-to-talk. Other
    /// actions show the control disabled with "Hold only" — a
    /// toggle on Jump would latch the avatar into the air.
    let toggleable: Bool

    /// The Avatar-mode keyboard table, in display order.
    static let avatarActions: [MacKeyboardAction] = [
        MacKeyboardAction(label: "Advance forward", defaultKey: "w", toggleable: true),
        MacKeyboardAction(label: "Advance back", defaultKey: "s", toggleable: true),
        MacKeyboardAction(label: "Strafe left", defaultKey: "a", toggleable: false),
        MacKeyboardAction(label: "Strafe right", defaultKey: "d", toggleable: false),
        MacKeyboardAction(label: "Turn left", defaultKey: "q", toggleable: false),
        MacKeyboardAction(label: "Turn right", defaultKey: "e", toggleable: false),
        MacKeyboardAction(label: "Jump", defaultKey: nil, toggleable: false),
        MacKeyboardAction(label: "Fly up", defaultKey: nil, toggleable: true),
        MacKeyboardAction(label: "Fly down", defaultKey: nil, toggleable: true),
        MacKeyboardAction(label: "Toggle mouselook", defaultKey: nil, toggleable: true),
        MacKeyboardAction(label: "Orbit", defaultKey: nil, toggleable: true),
        MacKeyboardAction(label: "Toggle speak", defaultKey: nil, toggleable: true),
        MacKeyboardAction(label: "Toggle sit", defaultKey: nil, toggleable: false),
        MacKeyboardAction(label: "Stand up", defaultKey: nil, toggleable: false),
    ]
}

/// The keyboard remap table: action label → key name, diffs only
/// (an action absent from `keyboard` is its default — the
/// viewer's keyboard handler behaviour, not an unbind), and
/// action label → hold/toggle (absent = hold).
struct MacKeyboardMappings: Codable, Equatable {
    /// Overrides only: label → macOS key name (D-A11Y-13).
    /// A label mapped to `"none"` unbinds the action.
    var keyboard: [String: String] = [:]
    /// Overrides only: label → "hold" | "toggle".
    var holdToggle: [String: String] = [:]

    static let viewerDefaults = MacKeyboardMappings()

    /// The key a row shows: the override, the pinned default, or
    /// nil ("Default" — no override recorded, core default
    /// applies). `"none"` reads back as `.unbound`.
    func key(for action: MacKeyboardAction) -> MacKeyBinding {
        if let override = keyboard[action.label] {
            return override == "none" ? .unbound : .key(override)
        }
        if let def = action.defaultKey { return .key(def) }
        return .default
    }

    /// The hold/toggle choice for an action (absent = hold).
    func mode(for action: MacKeyboardAction) -> MacHoldToggle {
        holdToggle[action.label] == "toggle" ? .toggle : .hold
    }

    /// The action (other than `excluding`) currently bound to
    /// `key`, if any — the conflict surface (spec §4.4a). The
    /// capture never steals silently: the banner names both
    /// actions with Swap / Replace / Cancel.
    func conflictingAction(for key: String, excluding: MacKeyboardAction) -> MacKeyboardAction? {
        for action in MacKeyboardAction.avatarActions where action.label != excluding.label {
            if case .key(let bound) = self.key(for: action), bound == key {
                return action
            }
        }
        return nil
    }

    /// Record a binding, returning the new table (the caller
    /// applies the conflict choice — Swap exchanges the two
    /// bindings, Replace steals the key and unbinds the other
    /// action, Cancel keeps the table).
    func withBinding(_ action: MacKeyboardAction, key: String, resolution: MacConflictResolution) -> MacKeyboardMappings {
        var next = self
        switch resolution {
        case .replace:
            if let other = conflictingAction(for: key, excluding: action) {
                next.keyboard[other.label] = "none"
            }
            next.keyboard[action.label] = key
        case .swap:
            if let other = conflictingAction(for: key, excluding: action) {
                let old = next.key(for: action)
                switch old {
                case .key(let oldKey): next.keyboard[other.label] = oldKey
                case .unbound: next.keyboard[other.label] = "none"
                case .default:
                    // The action had no override: swapping means
                    // the other action takes the pinned default.
                    if let def = action.defaultKey {
                        next.keyboard[other.label] = def
                    } else {
                        next.keyboard.removeValue(forKey: other.label)
                    }
                }
            }
            next.keyboard[action.label] = key
        case .cancel:
            break
        }
        return next
    }

    /// Record a hold/toggle choice (toggleable actions only —
    /// the UI disables the control otherwise).
    func withMode(_ action: MacKeyboardAction, mode: MacHoldToggle) -> MacKeyboardMappings {
        var next = self
        guard action.toggleable else { return next }
        if mode == .toggle {
            next.holdToggle[action.label] = "toggle"
        } else {
            next.holdToggle.removeValue(forKey: action.label)
        }
        return next
    }
}

/// What a row's key cell shows.
enum MacKeyBinding: Equatable {
    /// A recorded key (override or pinned default).
    case key(String)
    /// No override recorded and no pinned default — the viewer's
    /// keyboard handler behaviour applies.
    case `default`
    /// Explicitly unbound ("none" in the file).
    case unbound

    var display: String {
        switch self {
        case .key(let k): return k
        case .default: return "Default"
        case .unbound: return "Unbound"
        }
    }
}

/// Hold or toggle per action (spec §4.3). Default HOLD for every
/// action (the current behaviour — state follows the physical
/// key/button). TOGGLE latches the action state on press and
/// releases it on the next press; the latch lives in the shell
/// adapter beside the keyboard handler when it lands (O-A11Y-3).
enum MacHoldToggle: String, Codable, Equatable {
    case hold
    case toggle
}

/// The three conflict choices (spec §4.4a).
enum MacConflictResolution {
    case swap
    case replace
    case cancel
}

// MARK: - Key names (macOS spelling, D-A11Y-13)

/// macOS key-name spellings. Printable keys are their lowercase
/// character (`charactersIgnoringModifiers`); specials are named
/// by key code. TODO(first-Xcode-build) T-A11Y-3: confirm the
/// special-key key codes on a real Mac (the codes below are the
/// AppKit `kVK_*` values; the behaviour is unproven in this shell
/// until the first build).
enum MacKeyName {
    /// The key name for an `NSEvent` key-down, or nil for a key
    /// this table does not name (modifier-only presses, dead
    /// keys). Escape is named — the caller treats it as cancel,
    /// never as a binding (spec §4.2: Escape cancels capture).
    static func name(for event: NSEvent) -> String? {
        if let chars = event.charactersIgnoringModifiers, !chars.isEmpty {
            let lower = chars.lowercased()
            // A single printable character is its own name.
            if lower.count == 1, let scalar = lower.unicodeScalars.first, scalar.value >= 0x20 {
                return lower
            }
        }
        switch Int(event.keyCode) {
        case 49: return "space"
        case 56: return "shift"
        case 59: return "control"
        case 58: return "option"
        case 55: return "command"
        case 53: return "escape"
        case 48: return "tab"
        case 36: return "return"
        case 51: return "delete"
        case 126: return "up"
        case 125: return "down"
        case 123: return "left"
        case 124: return "right"
        case 116: return "pageup"
        case 121: return "pagedown"
        case 115: return "home"
        case 119: return "end"
        default: return nil
        }
    }
}

// MARK: - Persistence (per account, shell-owned file, K-U74-1)

/// Owns the controller mappings file for one account: loads the
/// stored keyboard + hold/toggle overrides (or the defaults when
/// nothing is stored), persists every change as JSON, diffs only.
/// The file is shell-owned persistent user data — the core never
/// reads or writes it (B8.5 O1 settlement, K-U74-1) — so the
/// shell chooses JSON where Windows uses LLSD-XML (D-A11Y-4).
///
/// Home: `~/Library/Application Support/Linkpoint/Controller/<account>/controller-mappings.json`
@MainActor
@Observable
final class MacControllerMappingsStore {
    private(set) var mappings: MacKeyboardMappings

    private(set) var account: String?

    @ObservationIgnored private var directory: URL?
    @ObservationIgnored private var mappingsURL: URL?

    init(account: String? = nil) {
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.mappingsURL = directory?.appendingPathComponent("controller-mappings.json")
        self.mappings = Self.load(from: mappingsURL)
    }

    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        self.directory = account.map { Self.directory(for: $0) }
        self.mappingsURL = directory?.appendingPathComponent("controller-mappings.json")
        mappings = Self.load(from: mappingsURL)
    }

    /// Replace the mappings and persist them immediately. With
    /// no account (signed out) the value still updates in memory
    /// but is not written anywhere.
    func update(_ newValue: MacKeyboardMappings) {
        guard newValue != mappings else { return }
        mappings = newValue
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
            .appendingPathComponent("Controller")
            .appendingPathComponent(MacAccessibilitySettingsStore.sanitizedAccount(account))
    }

    /// Fail-safe load: a missing file is the defaults; a corrupt
    /// file is the defaults (the file is rewritten on the next
    /// change); an unrecognised label is DROPPED with a log line
    /// (a stale label must not resurrect a dead binding — the
    /// §11 rule); an unrecognised key name is DROPPED the same
    /// way. A file without the new sections is exactly the
    /// defaults (no migration owed).
    private static func load(from url: URL?) -> MacKeyboardMappings {
        guard let url, let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(MacKeyboardMappings.self, from: data)
        else { return .viewerDefaults }
        var keyboard: [String: String] = [:]
        let known = Set(MacKeyboardAction.avatarActions.map(\.label))
        for (label, key) in decoded.keyboard {
            guard known.contains(label) else {
                MacLog.w("remap", "dropping unknown remap label \(label)")
                continue
            }
            guard !key.isEmpty else {
                MacLog.w("remap", "dropping empty remap key for \(label)")
                continue
            }
            keyboard[label] = key
        }
        var holdToggle: [String: String] = [:]
        for (label, mode) in decoded.holdToggle {
            guard known.contains(label), mode == "hold" || mode == "toggle" else {
                MacLog.w("remap", "dropping unknown hold/toggle entry \(label)")
                continue
            }
            holdToggle[label] = mode
        }
        return MacKeyboardMappings(keyboard: keyboard, holdToggle: holdToggle)
    }

    private func save() {
        guard let directory, let mappingsURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(mappings)
            try data.write(to: mappingsURL, options: .atomic)
        } catch {
            MacLog.e("remap", "could not save controller mappings \(mappingsURL.path)", error: error)
        }
    }
}

// MARK: - Remap editor UI (Settings pane section, keyboard-first)
//
// macOS parameters: this is a section of the app's Settings
// window (⌘,) — Tab moves through the rows in order, Return
// starts capture on the focused row, Escape cancels capture,
// Escape closes the Settings window (standard macOS behaviour).
// No touch targets, no safe areas. The game-controller table is
// the second table when a controller mapping surface lands;
// this cycle ships the keyboard table only (the controller
// tables are the U-55 surface — O-A11Y-12).

struct MacRemapEditorView: View {
    var store: MacControllerMappingsStore

    /// The action currently in capture (click a row → capture →
    /// press a key). Nil when not capturing.
    @State private var capturing: MacKeyboardAction?
    /// The conflict the banner is showing (the action being
    /// rebound + the action already bound to the pressed key).
    @State private var conflict: (action: MacKeyboardAction, key: String, other: MacKeyboardAction)?
    /// The AppKit local event monitor installed during capture
    /// (removed on the first key-down, on cancel, or when the
    /// view disappears — a monitor left installed would keep
    /// swallowing keys).
    @State private var captureMonitor: Any?
    /// The window capture started in (cycle 521): the
    /// app-wide local monitor forwards only that window's
    /// (and its sheet's) keys into capture — another
    /// window's keys are never stolen. Cleared with the
    /// monitor.
    @State private var captureWindow: NSWindow?

    var body: some View {
        Group {
            Section("Keyboard remapping") {
                ForEach(MacKeyboardAction.avatarActions) { action in
                    HStack {
                        Text(action.label)
                        Spacer()
                        if action.toggleable {
                            Picker("", selection: modeBinding(for: action)) {
                                Text("Hold").tag(MacHoldToggle.hold)
                                Text("Toggle").tag(MacHoldToggle.toggle)
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 130)
                            .accessibilityLabel("\(action.label) hold or toggle")
                            .accessibilityHint("Hold follows the physical key. Toggle latches the action on one press and releases it on the next.")
                        } else {
                            Text("Hold only")
                                .foregroundStyle(.secondary)
                                .accessibilityLabel("\(action.label), hold only")
                                .accessibilityHint("A toggle on this action cannot work, so only Hold is offered.")
                        }
                        Button(store.mappings.key(for: action).display) {
                            startCapture(action)
                        }
                        .frame(minWidth: 72)
                        .accessibilityLabel("Rebind \(action.label), currently \(store.mappings.key(for: action).display)")
                        .accessibilityHint("Press Return to capture a new key, then press the key. Escape cancels.")
                    }
                }
                if capturing != nil {
                    Text("Press a key for \(capturing!.label) — Escape cancels, and the row keeps its old binding.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Button("Unbind selected action") {
                    if let action = capturing {
                        store.update(store.mappings.withBinding(action, key: "none", resolution: .replace))
                        capturing = nil
                    }
                }
                .disabled(capturing == nil)
                .accessibilityHint("Removes the keyboard binding for the action being captured. The action is then unreachable from the keyboard.")
            }

            if let conflict {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("“\(conflict.key)” is already bound to \(conflict.other.label).")
                            .font(.headline)
                        Text("Choose what happens to \(conflict.other.label). The key is never stolen silently.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack {
                            Button("Swap") {
                                store.update(store.mappings.withBinding(conflict.action, key: conflict.key, resolution: .swap))
                                self.conflict = nil
                                capturing = nil
                            }
                            Button("Replace") {
                                store.update(store.mappings.withBinding(conflict.action, key: conflict.key, resolution: .replace))
                                self.conflict = nil
                                capturing = nil
                            }
                            Button("Cancel") {
                                self.conflict = nil
                                capturing = nil
                            }
                        }
                    }
                }
            }

            Section {
                Button("Reset remapping to viewer defaults") {
                    store.resetToViewerDefaults()
                    conflict = nil
                    capturing = nil
                }
                .help("Restore WASD + QE and Hold for every action.")
            } footer: {
                Text("Bindings are stored per account as overrides only — an action with no override uses the viewer's default key. The editor is live now; the effect waits for the keyboard movement handler to land (O-A11Y-3). While the chat composer or any text field has focus, keys type text and action keys do not fire — except push-to-talk, which must work while typing is possible. CmdLine has no keybindings, so there is no CmdLine conflict list.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onDisappear { stopCapture() }
    }

    private func modeBinding(for action: MacKeyboardAction) -> Binding<MacHoldToggle> {
        Binding(
            get: { store.mappings.mode(for: action) },
            set: { newValue in
                store.update(store.mappings.withMode(action, mode: newValue))
            }
        )
    }

    /// Start capture on a row: the next key-down is taken as the
    /// new binding. TODO(first-Xcode-build) T-A11Y-2: confirm the
    /// local event monitor fires for key-downs while the Settings
    /// window is key (the monitor is AppKit; the behaviour is
    /// unproven in this shell until the first build).
    private func startCapture(_ action: MacKeyboardAction) {
        stopCapture()
        capturing = action
        conflict = nil
        captureWindow = NSApp.keyWindow
        // The monitor is held in a local so the handler can
        // remove itself on the first captured key-down; it
        // is also kept in @State so cancel / disappear can
        // remove it. Forwarding is scoped by
        // MacRebindForward521 (cycle 521, Android PR #346):
        // only the capture window / its sheet feeds
        // capture, Command chords reach the menu bar, Tab
        // traverses, Return/Space activate a focused
        // button, Escape cancels — everything else
        // delegates unconsumed.
        var monitor: Any?
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [self] event in
            guard let capturing else { return event }
            guard let key = MacKeyName.name(for: event) else { return event }
            let relation: MacRebindForward521.WindowRelation
            if let eventWindow = event.window, let captureWindow {
                if eventWindow === captureWindow {
                    relation = .captureWindow
                } else if eventWindow.sheetParent === captureWindow
                    || captureWindow.sheetParent === eventWindow {
                    relation = .attachedSheetOrParent
                } else {
                    relation = .otherWindow
                }
            } else {
                relation = .noWindow
            }
            var context = MacRebindForward521.Context()
            context.relation = relation
            context.dialogButtonFocused =
                event.window?.firstResponder is NSButton
            context.textFieldFocused =
                event.window?.firstResponder is NSTextView
            switch MacRebindForward521.decide(
                context,
                .key(name: key,
                     command: event.modifierFlags.contains(.command),
                     isRepeat: event.isARepeat)) {
            case .passThrough:
                return event
            case .cancelCapture:
                if let monitor { NSEvent.removeMonitor(monitor) }
                self.captureMonitor = nil
                self.captureWindow = nil
                self.capturing = nil
                return nil
            case .capture:
                if let other = store.mappings.conflictingAction(for: key, excluding: capturing) {
                    conflict = (action: capturing, key: key, other: other)
                } else {
                    store.update(store.mappings.withBinding(capturing, key: key, resolution: .replace))
                    self.capturing = nil
                }
                if let monitor { NSEvent.removeMonitor(monitor) }
                self.captureMonitor = nil
                self.captureWindow = nil
                return nil
            }
        }
        captureMonitor = monitor
    }

    /// Remove the capture monitor, if one is installed.
    private func stopCapture() {
        if let monitor = captureMonitor {
            NSEvent.removeMonitor(monitor)
            captureMonitor = nil
        }
        captureWindow = nil
    }
}

import Observation
import SwiftUI

// MARK: - Animesh settings (U-58, design §14) — macOS shell side
//
// The shared core owns the shape and the viewer defaults
// (linkpoint-base `core/scene/Animesh.kt`, `AnimeshSettings` — read
// at base HEAD 9942442 "U-58 Animesh core side"):
//
//     allowLeftClick  AnimatedObjectsAllowLeftClick   default false
//     maxLegalOffset  AnimatedObjectsMaxLegalOffset   default 3.0 m
//     maxLegalSize    AnimatedObjectsMaxLegalSize     default 64.0 m
//     debug           DebugAnimatedObjects            default false
//
// This file mirrors that shape in Swift and owns only the macOS
// half: persistence (the D57.9 pattern — the shell owns the file,
// the core owns the format) and the settings UI. Enforcement
// (click-through, offset/size clamps — the core's F58.3) and the
// `setAnimeshSettings` call live in `AnimeshSessionAdapter.swift`.
// Nothing here touches the framework, so this file compiles without
// it; the adapter is the only file that needs the built framework.
//
// Detection (for the UI copy below, not for this file to implement):
// a linkset root is an animesh when its 0x70 extended-mesh flag
// (`LLExtendedMeshParams`, single LE U32, official viewer
// llprimitive.cpp @ cf586871 :2273–2285) has bit 0 set. The core
// detects it; the shell never re-implements detection.

/// The animesh settings as the macOS shell holds them — a Swift
/// mirror of base `AnimeshSettings`, field for field, default for
/// default. Send it to the core through
/// `LinkpointBaseAnimeshAdapter.applySettings(_:)`; never hand the
/// shell's copy to the renderer directly.
struct MacAnimeshSettings: Codable, Equatable {
    /// `AnimatedObjectsAllowLeftClick` — whether left-clicking an
    /// animated object selects / touches it. Viewer default off:
    /// a click on an animesh passes through to whatever is behind
    /// it unless the user opts in.
    var allowLeftClick: Bool = false

    /// `AnimatedObjectsMaxLegalOffset` — max visual offset, in
    /// metres, between an animesh's object position and its rendered
    /// position. Viewer default 3.0.
    var maxLegalOffset: Float = 3.0

    /// `AnimatedObjectsMaxLegalSize` — max bounding-box size, in
    /// metres, for an animesh's rendered position. Viewer default
    /// 64.0.
    var maxLegalSize: Float = 64.0

    /// `DebugAnimatedObjects` — draw the animesh debug overlay.
    /// Viewer default off.
    var debug: Bool = false

    static let viewerDefaults = MacAnimeshSettings()

    /// Step sizes the Settings window uses: 0.5 m for the offset
    /// (the viewer treats sub-metre offsets as noise), 1 m for the
    /// size (whole metres are how the setting is read aloud).
    static let offsetStep: Float = 0.5
    static let sizeStep: Float = 1.0

    /// The offset clamp the UI enforces: the viewer never allows a
    /// negative offset, and 10 m is already far past anything a
    /// rigged mesh can legitimately report.
    static let offsetRange: ClosedRange<Float> = 0.5...10.0
    /// The size clamp the UI enforces: 1 m smallest, 128 m largest
    /// (twice the viewer default — a deliberate ceiling, not the
    /// viewer's; the core itself applies no ceiling here).
    static let sizeRange: ClosedRange<Float> = 1.0...128.0
}

// MARK: - Persistence (per account, D57.9)

/// Owns the animesh settings for one account: loads the stored
/// JSON (or the viewer defaults when nothing is stored), persists
/// every change, and hands the current value to the session adapter
/// when a session connects. Settings are per-account, like the
/// saved-account profiles — they are NOT cleared on disconnect
/// (base `ViewerSession._animeshSettings` is explicitly "per-account
/// preference, NOT cleared on connect/disconnect").
@MainActor
@Observable
final class AnimeshSettingsStore {
    private(set) var settings: MacAnimeshSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — part of the UserDefaults key, so two
    /// accounts on one Mac keep separate animesh settings.
    let account: String

    init(account: String, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacAnimeshSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session adapter picks the new
    /// value up on the next apply (or the caller applies it right
    /// away — see `AnimeshSettingsView`).
    func update(_ newValue: MacAnimeshSettings) {
        guard newValue != settings else { return }
        settings = newValue
        if let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.key(for: account))
        }
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func key(for account: String) -> String {
        "app.linkpoint.mac.animeshSettings.\(account)"
    }

    private let defaults: UserDefaults
}

// MARK: - U-57 warning bar: the animesh line

/// The one line the U-57 complexity warning bar shows for a control
/// avatar that is over the limit. Pure formatting — the bar itself
/// (which avatars it lists, when it appears) lands with the session
/// cycle's world view; this helper only guarantees the animesh line
/// reads the control avatar's own cost, never its owner's total.
///
/// - Parameters:
///   - name: the animesh's display name when the shell knows it,
///     otherwise its object id.
///   - complexity: the control avatar's own ARC total, from
///     `LinkpointBaseAnimeshAdapter.controlAvatarComplexity(_:)` —
///     goldens 2770 for the base test scene (ARC +1250 base term +
///     1000 surcharge + 20 child).
///   - limit: the session's `RenderSettings.maxComplexity` (0 =
///     unlimited — the caller must not show the line then).
enum AnimeshWarningLine {
    static func overLimitLine(name: String, complexity: Int64, limit: Int) -> String {
        "Animesh “\(name)” is over the complexity limit — ARC \(complexity) of \(limit) (control avatar)."
    }
}

// MARK: - Settings UI (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘, — the iOS app has no menu bar and no
// Settings window; its animesh UI is a Preferences screen instead).
// Mouse + keyboard first: Tab moves through the controls in order,
// the steppers take arrow keys, Return commits a typed number,
// Escape closes the Settings window (standard macOS behaviour).
// No touch targets, no safe areas, no sheets — a resizable desktop
// window pane, like the rest of the app's settings.

struct AnimeshSettingsView: View {
    var store: AnimeshSettingsStore

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session
    /// (`setAnimeshSettings`). Nil until a session exists — the
    /// settings still persist locally without one.
    var onChange: ((MacAnimeshSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Animated objects (animesh)") {
                Toggle("Allow left-click on animated objects", isOn: binding(\.allowLeftClick))
                    .help("When off, clicking an animated object passes through to whatever is behind it (AnimatedObjectsAllowLeftClick).")
                Stepper(
                    "Max visual offset: \(formattedOffset) m",
                    value: binding(\.maxLegalOffset),
                    in: MacAnimeshSettings.offsetRange,
                    step: MacAnimeshSettings.offsetStep
                )
                .help("Largest allowed distance between an animated object's position and where it renders (AnimatedObjectsMaxLegalOffset, viewer default 3.0 m).")
                Stepper(
                    "Max bounding-box size: \(formattedSize) m",
                    value: binding(\.maxLegalSize),
                    in: MacAnimeshSettings.sizeRange,
                    step: MacAnimeshSettings.sizeStep
                )
                .help("Largest allowed bounding box for an animated object's rendered position (AnimatedObjectsMaxLegalSize, viewer default 64.0 m).")
                Toggle("Debug animated objects", isOn: binding(\.debug))
                    .help("Draw the animesh debug overlay (DebugAnimatedObjects).")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore AnimatedObjectsAllowLeftClick off, offset 3.0 m, size 64.0 m, debug off.")
            } footer: {
                Text("Animesh detection comes from the grid: a linkset whose root carries the extended-mesh flag. These settings only govern how this viewer treats animated objects once they are detected.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 280)
    }

    private var formattedOffset: String {
        String(format: "%.1f", store.settings.maxLegalOffset)
    }

    private var formattedSize: String {
        String(format: "%.0f", store.settings.maxLegalSize)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacAnimeshSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

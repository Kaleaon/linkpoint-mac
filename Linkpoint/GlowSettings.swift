import Observation
import SwiftUI

// MARK: - Glow settings (design §6, E-5; mirror cycle 45) — macOS shell side
//
// The shared core owns the shape and the viewer defaults — the
// Android trunk's `GlowSettings` (`core/scene/Glow.kt`, read at
// the trunk's E-5 landing) — and this file mirrors that shape in
// Swift, field for field, default for default (`Glow.swift`). It
// owns only the macOS half: persistence (the LOD precedent — the
// shell owns the store, the core owns the format) and the settings
// UI. Enforcement (the bloom options feed — the Filament Metal
// view's `setBloomOptions` equivalent) lives in
// `GlowSessionAdapter.swift`. Nothing here touches the framework,
// so this file compiles without it; the adapter is the only file
// that needs the built framework.
//
// What the pane edits — and what it deliberately does not:
//   * Editable: enabled (`RenderGlow`), strength
//     (`RenderGlowStrength` 0–1), iterations
//     (`RenderGlowIterations` — the blur kernel is iterations × 2,
//     clamped to Filament's 3–12 levels), resolution power
//     (`RenderGlowResolutionPow` — the glow buffer is
//     `1 << pow`, clamped to 512).
//   * NOT editable: `minLuminance` (9999 — INERT in the viewer,
//     `pipeline.cpp:7381` hardcodes it; the pane shows it
//     read-only so nobody "fixes" it into doing something the
//     viewer does not do), `width` (1.3 — NO Filament analogue
//     and NO knob, by decision), `noise` (on — dropped in the
//     Filament route, no noise input on `BloomOptions`), `hdr`
//     (off — the viewer glow buffers are `GL_RGBA`), the extract
//     weights (`lumWeights` / `warmthWeights` / `warmthAmount` /
//     `maxExtractAlpha` — the extract path, inert at the
//     defaults). Those rows are disabled with honest captions, the
//     ROTATE-toggle precedent — visible, never live.

// MARK: - Persistence (UserDefaults, per machine — the LOD precedent)

/// Owns the glow settings: loads the stored JSON (or the viewer
/// defaults when nothing is stored or the stored JSON fails to
/// decode), persists every change. The store is deliberately
/// UserDefaults, not a per-account file: glow is a rendering pref,
/// and its per-machine vs per-account scope is UNDECIDED (the
/// LOD O-LOD-UI-4 open item) — UserDefaults is the interim
/// per-machine home, and the store is the one seam that moves if
/// Joe decides per-account. The key is the spec §7-style key for
/// this setting.
@MainActor
@Observable
final class MacGlowSettingsStore {
    private(set) var settings: MacGlowSettings

    @ObservationIgnored private let defaults: UserDefaults
    private static let glowSettingsKey = "linkpoint.glowSettings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.glowSettingsKey),
           let stored = try? JSONDecoder().decode(MacGlowSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Replace the settings and persist them immediately. Called
    /// from the Settings window; the session cycle picks the new
    /// value up on the next apply (see `GlowSettingsView`).
    func update(_ newValue: MacGlowSettings) {
        guard newValue != settings else { return }
        settings = newValue
        if let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.glowSettingsKey)
        }
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window (opened
// from the menu bar, ⌘, — the iOS app has no menu bar and no
// Settings window; its glow UI is a Preferences screen instead).
// Mouse + keyboard first: Tab moves through the controls in order,
// the slider takes arrow keys, the steppers take arrow keys,
// Return commits a typed number, Escape closes the Settings window
// (standard macOS behaviour). No touch targets, no safe areas, no
// sheets — a resizable desktop window pane, like the rest of the
// app's settings. The animesh pane (`AnimeshSettings.swift`) is
// the pattern this pane follows.

struct GlowSettingsView: View {
    var store: MacGlowSettingsStore

    /// Called after every change so the session cycle can push the
    /// new settings into the connected session's glow adapter.
    /// Nil until a session exists — the settings still persist
    /// locally without one.
    var onChange: ((MacGlowSettings) -> Void)? = nil

    /// The iterations the pane offers: 1…6, so the kernel pass
    /// count (iterations × 2) stays inside Filament's 3–12 levels
    /// without the resolver having to clamp (iterations 1 → 2
    /// passes clamps to 3 levels; the label says so).
    static let iterationsRange: ClosedRange<Int> = 1...6
    /// The resolution powers the pane offers: 7…10, so the glow
    /// buffer (`1 << pow`) runs 128…1024 before the 512 buffer
    /// clamp; the label shows the resolved buffer size.
    static let resolutionPowRange: ClosedRange<Int> = 7...10

    var body: some View {
        Form {
            Section("Glow / bloom") {
                Toggle("Enable glow / bloom", isOn: binding(\.enabled))
                    .help("RenderGlow — the viewer's glow gate (pipeline.cpp:7370). Off clears the glow buffer and the combine adds black; post-processing turns off with it.")
                Slider(
                    value: binding(\.strength),
                    in: 0...1,
                    step: 0.05
                ) {
                    Text("Strength")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("1")
                }
                .help("RenderGlowStrength — the Filament bloom strength (0–1, viewer default 0.325). The viewer's combine adds the blurred glow with no strength of its own; the strength lives in the blur (glowF.glsl:29).")
                Text("Strength: \(formattedStrength)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Stepper(
                    "Blur iterations: \(store.settings.iterations) (\(resolvedLevels) blur levels)",
                    value: binding(\.iterations),
                    in: Self.iterationsRange
                )
                .help("RenderGlowIterations — the viewer's blur kernel is iterations × 2 passes (pipeline.cpp:7424), clamped to Filament's 3–12 levels. Default 2 → 4 levels.")
                Stepper(
                    "Glow resolution: \(resolvedResolution) px (2^\(store.settings.resolutionPow))",
                    value: binding(\.resolutionPow),
                    in: Self.resolutionPowRange
                )
                .help("RenderGlowResolutionPow — the glow buffer is 1 << pow, clamped to 512 (createGLBuffers). Default 9 → 512 px.")
            }

            Section("Viewer values carried, not applied") {
                Text("Minimum luminance: 9999 (inert — the viewer hardcodes it, pipeline.cpp:7381; the brightness auto-glow path never triggers at the defaults).")
                    .disabled(true)
                Text("Blur width: 1.3 (no Filament analogue — Filament's spread comes from resolution + levels, not a sample width; there is no width knob).")
                    .disabled(true)
                Text("Noise / dither: on in the viewer (dropped — no noise input on Filament BloomOptions).")
                    .disabled(true)
                Text("HDR glow buffers: off (the viewer glow buffers are GL_RGBA; Filament blooms on its own HDR buffer).")
                    .disabled(true)
                Text("Extract weights: luminance (1, 0, 0), warmth (1, 0.5, 0.7), warmth amount 0, max extract alpha 0.25 — the extract path, inert while minimum luminance is 9999.")
                    .disabled(true)
            } footer: {
                Text("Filament blooms any pixel over 1.0, while the viewer blooms only the glow alpha — the mismatch is honest and recorded in docs/GLOW-BLOOM-MACOS.md. On-device tuning is owed.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore glow on, strength 0.325, iterations 2, resolution power 9, and the carried viewer values above.")
            } footer: {
                Text("Glow is the alpha of the per-face emissive attribute — a face glows when its texture entry carries glow, not when it is bright. The Settings pane governs the bloom post chain only.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 380)
    }

    private var formattedStrength: String {
        String(format: "%.2f", store.settings.strength)
    }

    /// The Filament blur levels the current iterations resolve to
    /// (`macResolveGlowBloom` clamps iterations × 2 into 3–12).
    private var resolvedLevels: Int {
        macResolveGlowBloom(enabled: store.settings.enabled, settings: store.settings).levels
    }

    /// The glow buffer size the current resolution power resolves
    /// to (`macGlowBufferResolution` clamps `1 << pow` to 512).
    private var resolvedResolution: Int {
        macGlowBufferResolution(resolutionPow: store.settings.resolutionPow)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacGlowSettings, Value>) -> Binding<Value> {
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

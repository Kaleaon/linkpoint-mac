import Observation
import SwiftUI

// MARK: - Aurora settings (mirror cycle 181, Android c6c98df0) — macOS shell side
//
// The macOS half of the trunk's aurora settings: `Prefs.kt`
// (`auroraGodRaysEnabled` / `auroraGodRaysIntensity` /
// `auroraSkyEnabled` / `auroraSkyIntensity` /
// `auroraFogDensityMultiplier` / `auroraBloomStrength` /
// `auroraProgressiveAvatarStreaming`, landed in c6c98df0) and
// the LIGHTING tab of `GraphicsSettingsSection.kt` ("Aurora
// Atmosphere & Shaders") plus the "Progressive Avatar Load-In"
// row of its OTHER section and the "Atmosphere & Aurora"
// section of `PhototoolsDrawer.kt` (the force-preview chip and
// the four sliders). This file mirrors that shape in Swift,
// field for field, default for default
// (`MacAuroraRenderSettings` in `AuroraAtmosphere.swift`). It
// owns only the macOS half: persistence (the LOD precedent —
// the shell owns the store, the core owns the format) and the
// settings UI. Enforcement (the solver feeding the Filament
// Metal view's fog / bloom / aurora pass) lives in the session
// adapter when it lands; nothing here touches the framework,
// so this file compiles without it.
//
// What the pane edits — and what it deliberately does not:
//   * Editable: god rays on/off + intensity (0–1), sky aurora
//     on/off + intensity (0–1), fog density multiplier (0–2),
//     bloom strength (0–1.5, disabled while glow is off — the
//     trunk's `enabled = glowOn`), progressive avatar
//     streaming on/off, and the force-preview toggle.
//   * NOT persisted: `skyAuroraForcePreview` — the trunk never
//     persists it (`ViewerHost.kt` hardcodes `false` at init;
//     `Prefs.kt` has no key for it). The store keeps it as
//     in-memory session state only (`forcePreview`), and
//     `update(_:)` strips it before persisting, so a relaunch
//     always starts with preview off — exactly the trunk's
//     behaviour.
//   * NOT enforced yet: `progressiveAvatarStreaming` is stored
//     because the trunk stores it, but its enforcement is the
//     SharedTextureStreamer / AdaptiveFrameGovernor follow-up
//     (queued, F181-B5) — the pane says so, and nothing here
//     pretends the toggle reorders streaming today.
//   * NOT editable: the curtain colours (emerald 0.14/0.92/0.60
//     and violet 0.56/0.24/0.90 — the trunk's constants, not
//     settings), the moon ray tint, and the solver's envelope
//     constants. Those live in `MacAuroraAtmosphere`, not in
//     a pane.

// MARK: - Persistence (UserDefaults, per machine — the LOD precedent)

/// Owns the aurora settings: loads the stored JSON (or the
/// trunk defaults when nothing is stored or the stored JSON
/// fails to decode), persists every change. The store is
/// deliberately UserDefaults, not a per-account file: aurora is
/// a rendering pref, and its per-machine vs per-account scope is
/// UNDECIDED (the LOD O-LOD-UI-4 open item) — UserDefaults is
/// the interim per-machine home, and the store is the one seam
/// that moves if Joe decides per-account.
@MainActor
@Observable
final class MacAuroraSettingsStore {
    private(set) var settings: MacAuroraRenderSettings

    /// The force-preview flag, held in memory for this session
    /// only — never persisted (see the file header). The pane
    /// binds its toggle to this; `effectiveSettings` folds it
    /// into the settings the session cycle applies.
    var forcePreview: Bool = false

    @ObservationIgnored private let defaults: UserDefaults
    private static let auroraSettingsKey = "linkpoint.auroraSettings"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.auroraSettingsKey),
           let stored = try? JSONDecoder().decode(MacAuroraRenderSettings.self, from: data) {
            // A stored force-preview (from an older build, or a
            // hand-edited default) never survives a launch.
            var clean = stored.normalized()
            clean.skyAuroraForcePreview = false
            self.settings = clean
        } else {
            self.settings = .default
        }
    }

    /// The settings a session applies: the persisted settings
    /// with the session-only force-preview flag folded in.
    var effectiveSettings: MacAuroraRenderSettings {
        var next = settings
        next.skyAuroraForcePreview = forcePreview
        return next
    }

    /// Replace the settings and persist them immediately. The
    /// force-preview flag is stripped before persisting — it is
    /// session state, not a stored preference (the trunk never
    /// persists it). Called from the Settings window; the
    /// session cycle picks the new value up on the next apply
    /// (see `AuroraSettingsView`).
    func update(_ newValue: MacAuroraRenderSettings) {
        var stored = newValue.normalized()
        stored.skyAuroraForcePreview = false
        guard stored != settings else { return }
        settings = stored
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: Self.auroraSettingsKey)
        }
    }

    /// Back to the trunk defaults, persisted; the force-preview
    /// flag is cleared too.
    func resetToViewerDefaults() {
        forcePreview = false
        update(.default)
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window (opened
// from the menu bar, ⌘,) — the iOS app has no menu bar and no
// Settings window; its aurora UI is a Graphics settings screen
// instead, and this pane does not copy it. Mouse + keyboard
// first: Tab moves through the controls in order, the sliders
// take arrow keys, Return commits a typed number, Escape closes
// the Settings window (standard macOS behaviour). No touch
// targets, no safe areas, no sheets — a resizable desktop
// window pane, like the rest of the app's settings. The glow
// pane (`GlowSettings.swift`) is the pattern this pane follows.

struct AuroraSettingsView: View {
    @Bindable var store: MacAuroraSettingsStore

    /// Whether glow / bloom is on (the trunk's `glowOn`): the
    /// bloom-strength slider is disabled while glow is off,
    /// because the strength has nothing to scale then. The app
    /// passes the glow store's `enabled` here; the default
    /// (`true`) is for previews without a glow store.
    var glowOn: Bool = true

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session's aurora
    /// adapter. Nil until a session exists — the settings still
    /// persist locally without one.
    var onChange: ((MacAuroraRenderSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Aurora Atmosphere & Shaders") {
                Toggle("Sun & Moon God Rays", isOn: binding(\.godRaysEnabled))
                    .help("Crepuscular radial light shafts around the sun and moon — the trunk's aurora_god_rays_enabled (default on). Off removes the god-ray quad from the scene.")
                if store.settings.godRaysEnabled {
                    Slider(
                        value: binding(\.godRaysIntensity),
                        in: 0...1,
                        step: 0.05
                    ) {
                        Text("God-Ray Intensity")
                    } minimumValueLabel: {
                        Text("0")
                    } maximumValueLabel: {
                        Text("1")
                    }
                    .help("Crepuscular god-ray intensity multiplier (default 0.65). The solver scales the shafts by this after the alignment, horizon, cloud, and off-screen envelopes.")
                    Text("God-Ray Intensity: \(formattedPercent(store.settings.godRaysIntensity))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Toggle("Night & Twilight Sky Aurora", isOn: binding(\.skyAuroraEnabled))
                    .help("Animated northern lights curtains across night and twilight skies — the trunk's aurora_sky_enabled (default on). Off removes the aurora dome from the scene.")
                if store.settings.skyAuroraEnabled {
                    Slider(
                        value: binding(\.skyAuroraIntensity),
                        in: 0...1,
                        step: 0.05
                    ) {
                        Text("Sky Aurora Intensity")
                    } minimumValueLabel: {
                        Text("0")
                    } maximumValueLabel: {
                        Text("1")
                    }
                    .help("Northern lights sky curtain intensity multiplier (default 0.55). The solver multiplies it by the twilight/night visibility curve.")
                    Text("Sky Aurora Intensity: \(formattedPercent(store.settings.skyAuroraIntensity))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Toggle("Force Sky Aurora Preview", isOn: $store.forcePreview)
                    .help("Shows the sky aurora regardless of sun elevation — the trunk's PhotoTools force-preview chip (skyAuroraForcePreview). Session-only: it is never persisted and resets on relaunch.")
                    .onChange(of: store.forcePreview) { _ in
                        onChange?(store.effectiveSettings)
                    }
                Slider(
                    value: binding(\.fogDensityMultiplier),
                    in: 0...2,
                    step: 0.05
                ) {
                    Text("Atmospheric Fog Density")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("2×")
                }
                .help("Scales height-aware atmospheric haze and directional sun inscatter (default 1× = region EEP baseline). 0 clears the dry-air fog; underwater fog is unaffected.")
                Text("Atmospheric Fog Density: \(formattedMultiplier(store.settings.fogDensityMultiplier))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(
                    value: binding(\.bloomStrength),
                    in: 0...1.5,
                    step: 0.05
                ) {
                    Text("Bloom Glow Strength")
                } minimumValueLabel: {
                    Text("0")
                } maximumValueLabel: {
                    Text("1.5×")
                }
                .disabled(!glowOn)
                .help(glowOn
                    ? "Adjusts bloom intensity across OpenGL ES & Filament (default 0.55). The Filament bloom strength is this × 0.65."
                    : "Enable Glow / Bloom (Glow pane) to apply bloom strength.")
                Text("Bloom Glow Strength: \(formattedMultiplier(store.settings.bloomStrength))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Streaming") {
                Toggle("Progressive Avatar Load-In", isOn: binding(\.progressiveAvatarStreaming))
                    .help("Streams your avatar, nearby residents, and worn attachments ahead of world scenery — the trunk's aurora_progressive_avatar_streaming (default on). Stored here, but NOT enforced yet: the streaming follow-up (F181-B5) owns the enforcement, so toggling this changes nothing in the world today.")
                Text("Progressive load-in is stored but not enforced yet — the SharedTextureStreamer / AdaptiveFrameGovernor follow-up (F181-B5) owns it. The toggle changes nothing in the world today.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } footer: {
                Text("The aurora solver, the fog options, and the bloom scaling are pure Swift in AuroraAtmosphere.swift; the sky-dome + god-ray pass is AuroraPass.swift. The world view that applies them does not exist yet (O85-1) — these settings persist and apply on the first build that has one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.default)
                }
                .help("Restore god rays on at 0.65, sky aurora on at 0.55, fog density 1×, bloom strength 0.55, progressive load-in on, and force-preview off.")
            } footer: {
                Text("Curtain colours (emerald / violet) and the moon ray tint are the trunk's constants, not settings — there is no colour picker, by decision, until a platform asks for one.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 380)
    }

    private func formattedPercent(_ value: Float) -> String {
        String(format: "%.0f%%", value * 100)
    }

    private func formattedMultiplier(_ value: Float) -> String {
        String(format: "%.2f×", value)
    }

    /// A binding onto one field of the stored settings: writes
    /// through to UserDefaults and notifies `onChange` with the
    /// effective settings (force-preview folded in) so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacAuroraRenderSettings, Value>) -> Binding<Value> {
        Binding(
            get: { store.settings[keyPath: keyPath] },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(store.effectiveSettings)
            }
        )
    }
}

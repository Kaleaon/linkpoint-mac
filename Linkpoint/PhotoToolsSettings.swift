import Observation
import SwiftUI

// MARK: - Photo tools settings (U-53, design §14) — macOS shell side
//
// The shared core owns the photo settings model
// (linkpoint-base `scene/PhotoTools.kt`, read at base remote
// main `f251ca87` — `PhotoSettings` / `DepthOfFieldSettings` /
// `LensFlareSettings` / `VignetteSettings` /
// `BlackAndWhiteSettings` / `MotionBlurSettings` /
// `ShadowDistanceSettings`; core half LANDED Nov 30, remote main
// `64bf57bc`, suite 955→986). This file mirrors the pane-level
// half in Swift and owns only the macOS half: the per-account
// photo setup (which effects are on and their values) and the
// settings UI. The rendering itself is the shell's Filament
// post-processing, which consumes the core model through the
// adapter (`PoserSessionAdapter.applyPhotoSettings`) — nothing
// here renders, and nothing here invents a Filament default:
// every field is nullable in the core, null means "not
// overridden — the shell leaves its own default alone", and the
// pane's unset fields stay nil.
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘,) — mouse + keyboard first,
// precise numeric steppers, no touch targets, no safe areas,
// no sheets. The iOS app has no menu bar and no Settings
// window; its photo UI is a sheet instead, and this pane does
// not copy it.
//
// Field-by-field provenance (Apple session 293, verified
// against the Filament 1.81.0 headers): depth of field —
// `DepthOfFieldOptions` (cocScale, maxApertureDiameter, ring
// counts, max circle of confusion) plus
// `Camera::setFocusDistance`; lens flare —
// `BloomOptions.lensFlare` (starburst, ghostCount,
// ghostSpacing, haloThickness, haloRadius, haloThreshold,
// chromaticAberration); vignette — `VignetteOptions`
// (midPoint, roundness, feather, color); black & white —
// color-grading saturation 0.0 in linear space; shadow distance
// — `LightManager::ShadowOptions.shadowFar` plus the three
// cascade split positions as fractions of `shadowFar`,
// independent of the camera far plane / draw distance.
// Motion blur has NO Filament 1.81.0 built-in (survey F293.3):
// the pane carries the setting so the shell can implement it
// with a custom post-process material, default off, and the pane
// says the effect is not applied until that material lands —
// nothing here pretends the effect exists.

// MARK: - The photo setup (the core's PhotoSettings, in Swift)
//
// One struct, flat (not nested per effect), so the UserDefaults
// store stays one Codable value and the view binds each field
// directly. The per-effect `enabled` flags are the pane's own:
// the core's `enabled` defaults to false, and an effect whose
// flag is off still carries its values (the core applies nothing
// for a disabled effect; the pane keeps the values so toggling
// back restores the setup).

/// The photo setup as the macOS shell holds it — one value per
/// post-processing effect, nil meaning "not overridden".
struct MacPhotoSettings: Codable, Equatable {
    // Depth of field.
    var depthOfFieldEnabled: Bool = false
    /// Focus distance in metres (`Camera::setFocusDistance`); nil = shell default.
    var focusDistance: Float? = nil
    /// `DepthOfFieldOptions.cocScale`; nil = shell default. Must be >= 0.
    var cocScale: Float? = nil
    /// `DepthOfFieldOptions.maxApertureDiameter`; nil = shell default. Must be > 0.
    var maxApertureDiameter: Float? = nil
    /// `DepthOfFieldOptions` ring counts; nil = shell default. Must be > 0.
    var ringCount: Int? = nil
    /// `DepthOfFieldOptions` maximum circle of confusion; nil = shell default. Must be >= 0.
    var maxCoc: Float? = nil

    // Lens flare.
    var lensFlareEnabled: Bool = false
    /// `BloomOptions` starburst; nil = shell default.
    var lensFlareStarburst: Bool? = nil
    /// Ghost image count; nil = shell default. Must be >= 0.
    var lensFlareGhostCount: Int? = nil
    /// Ghost spacing; nil = shell default. Must be >= 0.
    var lensFlareGhostSpacing: Float? = nil
    /// Halo thickness; nil = shell default. Must be >= 0.
    var lensFlareHaloThickness: Float? = nil
    /// Halo radius; nil = shell default. Must be >= 0.
    var lensFlareHaloRadius: Float? = nil
    /// Halo threshold; nil = shell default. Must be in [0, 1].
    var lensFlareHaloThreshold: Float? = nil
    /// Chromatic aberration amount; nil = shell default. Must be >= 0.
    var lensFlareChromaticAberration: Float? = nil

    // Vignette.
    var vignetteEnabled: Bool = false
    /// `VignetteOptions.midPoint`; nil = shell default. Must be in [0, 1].
    var vignetteMidPoint: Float? = nil
    /// `VignetteOptions.roundness`; nil = shell default. Must be in [-1, 1].
    var vignetteRoundness: Float? = nil
    /// `VignetteOptions.feather`; nil = shell default. Must be in [0, 1].
    var vignetteFeather: Float? = nil
    /// `VignetteOptions.color` as linear RGB; nil = shell default.
    var vignetteColor: MacVec3? = nil

    // Black & white.
    var blackAndWhiteEnabled: Bool = false

    // Motion blur — NO Filament built-in (see the file header).
    var motionBlurEnabled: Bool = false
    /// Blur strength (0 = none, 1 = full); nil = shell default. Must be in [0, 1].
    var motionBlurStrength: Float? = nil

    // Shadow distance, decoupled from draw distance.
    /// `shadowFar` in metres; nil = shell default (the viewer default applies). Must be > 0.
    var shadowFar: Float? = nil
    /// The three `cascadeSplitPositions`, ascending fractions of `shadowFar` in (0, 1).
    var cascadeSplitPositions: [Float]? = nil

    /// Everything off / unset: the shell renders exactly as it
    /// would with no photo setup (the core's `PhotoSettings.DEFAULT`).
    static let viewerDefaults = MacPhotoSettings()

    /// The core's range rules, applied by the pane before a
    /// value is stored (the core `require`s the same bounds —
    /// a pane-side clamp keeps the failure a quiet no-op
    /// instead of a core precondition crash). Nil always passes.
    static func isValid(_ settings: MacPhotoSettings) -> Bool {
        if let v = settings.focusDistance, v < 0 { return false }
        if let v = settings.cocScale, v < 0 { return false }
        if let v = settings.maxApertureDiameter, v <= 0 { return false }
        if let v = settings.ringCount, v <= 0 { return false }
        if let v = settings.maxCoc, v < 0 { return false }
        if let v = settings.lensFlareGhostCount, v < 0 { return false }
        if let v = settings.lensFlareGhostSpacing, v < 0 { return false }
        if let v = settings.lensFlareHaloThickness, v < 0 { return false }
        if let v = settings.lensFlareHaloRadius, v < 0 { return false }
        if let v = settings.lensFlareHaloThreshold, v < 0 || v > 1 { return false }
        if let v = settings.lensFlareChromaticAberration, v < 0 { return false }
        if let v = settings.vignetteMidPoint, v < 0 || v > 1 { return false }
        if let v = settings.vignetteRoundness, v < -1 || v > 1 { return false }
        if let v = settings.vignetteFeather, v < 0 || v > 1 { return false }
        if let v = settings.motionBlurStrength, v < 0 || v > 1 { return false }
        if let v = settings.shadowFar, v <= 0 { return false }
        if let splits = settings.cascadeSplitPositions {
            if splits.count != 3 { return false }
            if splits[0] >= splits[1] || splits[1] >= splits[2] { return false }
            if splits.contains(where: { $0 <= 0 || $0 >= 1 }) { return false }
        }
        return true
    }
}

// MARK: - Persistence (per account, UserDefaults)

/// Owns the photo setup for one account: loads the stored
/// setup (or the viewer defaults when nothing is stored),
/// persists every change, and hands the current value to the
/// session adapter when a session connects. The setup is
/// per-account, like the saved-account profiles — it is NOT
/// cleared on disconnect.
@MainActor
@Observable
final class MacPhotoSettingsStore {
    private(set) var settings: MacPhotoSettings

    /// The account these settings belong to (full name, e.g.
    /// "Linkpoint Tester") — part of the UserDefaults key, so
    /// two accounts on one Mac keep separate setups.
    private(set) var account: String?

    init(account: String? = nil, defaults: UserDefaults = .standard) {
        self.account = account
        self.defaults = defaults
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacPhotoSettings.self, from: data) {
            self.settings = stored
        } else {
            self.settings = .viewerDefaults
        }
    }

    /// Point the store at another account (called when the login
    /// changes): reloads that account's setup, or the viewer
    /// defaults when it has none. A nil account clears back to
    /// the defaults — another account's setup must never leak
    /// into this pane.
    func setAccount(_ account: String?) {
        guard account != self.account else { return }
        self.account = account
        if let account,
           let data = defaults.data(forKey: Self.key(for: account)),
           let stored = try? JSONDecoder().decode(MacPhotoSettings.self, from: data) {
            settings = stored
        } else {
            settings = .viewerDefaults
        }
    }

    /// Replace the setup and persist it immediately. Called
    /// from the Settings window; the session adapter picks the
    /// new value up on the next apply (or the caller applies it
    /// right away — see `PhotoToolsSettingsView`). With no
    /// account (signed out) the value still updates in memory
    /// but is not written anywhere — there is no account to
    /// file it under. An out-of-range setup is refused, not
    /// stored (the core `require`s the same bounds).
    func update(_ newValue: MacPhotoSettings) {
        guard MacPhotoSettings.isValid(newValue) else { return }
        guard newValue != settings else { return }
        settings = newValue
        if let account,
           let data = try? JSONEncoder().encode(newValue) {
            defaults.set(data, forKey: Self.key(for: account))
        }
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    static func key(for account: String) -> String {
        "app.linkpoint.mac.photoSettings.\(account)"
    }

    @ObservationIgnored private let defaults: UserDefaults
}

// MARK: - Settings UI (menu-bar Settings window, keyboard-first)
//
// macOS parameters: this is a pane of the app's Settings window
// (opened from the menu bar, ⌘,). Mouse + keyboard first:
// Tab moves through the controls in order, steppers take arrow
// keys, Return commits a value, Escape closes the Settings
// window (standard macOS behaviour). No touch targets, no safe
// areas, no sheets — a resizable desktop window pane, like the
// rest of the app's settings. The Glow pane (E-5) is the
// pattern; this pane does not copy iOS.

struct PhotoToolsSettingsView: View {
    var store: MacPhotoSettingsStore
    @ObservedObject var adapter: MacPoserSessionAdapter

    /// Called after every change so the session cycle can push
    /// the new setup into the connected session
    /// (`setPhotoSettings`). Nil until a session exists — the
    /// setup still persists locally without one.
    var onChange: ((MacPhotoSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Depth of field") {
                Toggle("Depth of field", isOn: binding(\.depthOfFieldEnabled))
                    .help("Filament DepthOfFieldOptions plus Camera focus distance. The shell's Filament post-processing consumes it; the core holds only the model.")
                Stepper("Focus distance: \(focusLabel)", value: focusBinding, in: 0...100, step: 0.5)
                    .help("Focus distance in metres (Camera::setFocusDistance). Unset = the shell's own default.")
                Stepper("Circle-of-confusion scale: \(cocLabel)", value: cocBinding, in: 0...10, step: 0.1)
                    .help("DepthOfFieldOptions.cocScale. Unset = the shell's own default.")
                Stepper("Max aperture diameter: \(apertureLabel)", value: apertureBinding, in: 0.1...100, step: 0.5)
                    .help("DepthOfFieldOptions.maxApertureDiameter. Unset = the shell's own default.")
                Stepper("Rings: \(ringLabel)", value: ringBinding, in: 1...16, step: 1)
                    .help("DepthOfFieldOptions ring counts. Unset = the shell's own default.")
                Stepper("Max circle of confusion: \(maxCocLabel)", value: maxCocBinding, in: 0...10, step: 0.1)
                    .help("DepthOfFieldOptions maximum circle of confusion. Unset = the shell's own default.")
            }

            Section("Lens flare") {
                Toggle("Lens flare", isOn: binding(\.lensFlareEnabled))
                    .help("Filament BloomOptions.lensFlare. The shell's Filament post-processing consumes it; the core holds only the model.")
                Toggle("Starburst", isOn: starburstBinding)
                    .help("BloomOptions starburst. Unset = the shell's own default.")
                Stepper("Ghosts: \(ghostCountLabel)", value: ghostCountBinding, in: 0...8, step: 1)
                    .help("Ghost image count. Unset = the shell's own default.")
                Stepper("Ghost spacing: \(ghostSpacingLabel)", value: ghostSpacingBinding, in: 0...2, step: 0.05)
                    .help("Ghost spacing. Unset = the shell's own default.")
                Stepper("Halo thickness: \(haloThicknessLabel)", value: haloThicknessBinding, in: 0...2, step: 0.05)
                    .help("Halo thickness. Unset = the shell's own default.")
                Stepper("Halo radius: \(haloRadiusLabel)", value: haloRadiusBinding, in: 0...2, step: 0.05)
                    .help("Halo radius. Unset = the shell's own default.")
                Stepper("Halo threshold: \(haloThresholdLabel)", value: haloThresholdBinding, in: 0...1, step: 0.05)
                    .help("Halo threshold, 0 to 1. Unset = the shell's own default.")
                Stepper("Chromatic aberration: \(chromaticLabel)", value: chromaticBinding, in: 0...2, step: 0.05)
                    .help("Chromatic aberration amount. Unset = the shell's own default.")
            }

            Section("Vignette") {
                Toggle("Vignette", isOn: binding(\.vignetteEnabled))
                    .help("Filament VignetteOptions. The shell's Filament post-processing consumes it; the core holds only the model.")
                Stepper("Mid point: \(midPointLabel)", value: midPointBinding, in: 0...1, step: 0.05)
                    .help("VignetteOptions.midPoint, 0 to 1. Unset = the shell's own default.")
                Stepper("Roundness: \(roundnessLabel)", value: roundnessBinding, in: -1...1, step: 0.05)
                    .help("VignetteOptions.roundness, -1 to 1. Unset = the shell's own default.")
                Stepper("Feather: \(featherLabel)", value: featherBinding, in: 0...1, step: 0.05)
                    .help("VignetteOptions.feather, 0 to 1. Unset = the shell's own default.")
            }

            Section("Black & white") {
                Toggle("Black & white", isOn: binding(\.blackAndWhiteEnabled))
                    .help("Color-grading saturation forced to 0 in linear space (View / ColorGrading). The shell's Filament post-processing consumes it; the core holds only the model.")
            }

            Section("Motion blur") {
                Toggle("Motion blur", isOn: binding(\.motionBlurEnabled))
                    .help("NO Filament 1.81.0 built-in (survey F293.3): the setting is carried so the shell can implement it with a custom post-process material (velocity buffer). Until that material lands, this toggle is stored and not applied — nothing here pretends the effect exists.")
                Stepper("Strength: \(blurLabel)", value: blurBinding, in: 0...1, step: 0.05)
                    .help("Blur strength, 0 = none, 1 = full. Unset = the shell's own default. Not applied until the custom post-process material lands.")
                Text("Not applied yet — Filament has no motion-blur built-in; the shell needs a custom post-process material first.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Shadow distance") {
                Text("Shadow distance is decoupled from draw distance (survey F293.4): shadowFar plus the three cascade splits, independent of the camera far plane.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Stepper("Shadow far: \(shadowFarLabel)", value: shadowFarBinding, in: 1...500, step: 5)
                    .help("LightManager ShadowOptions.shadowFar in metres. Unset = the viewer default applies.")
                Stepper("Cascade split 1: \(split1Label)", value: split1Binding, in: 0.01...0.99, step: 0.01)
                    .help("The first cascadeSplitPositions fraction of shadowFar, in (0, 1), ascending.")
                Stepper("Cascade split 2: \(split2Label)", value: split2Binding, in: 0.01...0.99, step: 0.01)
                    .help("The second cascadeSplitPositions fraction of shadowFar, in (0, 1), ascending.")
                Stepper("Cascade split 3: \(split3Label)", value: split3Binding, in: 0.01...0.99, step: 0.01)
                    .help("The third cascadeSplitPositions fraction of shadowFar, in (0, 1), ascending.")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Turn every effect off and unset every value.")
            } footer: {
                Text("Every unset value leaves the shell's own Filament default alone — the pane never invents one. The orbit camera and the snapshot/readback seam for taking the photo itself are out of scope here (U-61/U-66, shell-side follow-up).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 460, minHeight: 420)
    }

    // MARK: - Bindings

    /// A binding onto one field of the stored setup: writes
    /// through to UserDefaults and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacPhotoSettings, Value>) -> Binding<Value> {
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

    /// A binding onto one optional numeric field, presented as a
    /// Stepper over a Double: nil reads as the field's step
    /// minimum (the pane's "unset" display) and any edit sets
    /// the value. The label next to the Stepper says "unset"
    /// while the field is nil, so an unset value is never
    /// mistaken for a zero.
    private func optionalDoubleBinding(
        _ keyPath: WritableKeyPath<MacPhotoSettings, Float?>,
        unset: Double
    ) -> Binding<Double> {
        Binding(
            get: { store.settings[keyPath: keyPath].map { Double($0) } ?? unset },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = Float(newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }

    private func optionalIntBinding(
        _ keyPath: WritableKeyPath<MacPhotoSettings, Int?>,
        unset: Int
    ) -> Binding<Int> {
        Binding(
            get: { store.settings[keyPath: keyPath] ?? unset },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }

    private func optionalBoolBinding(
        _ keyPath: WritableKeyPath<MacPhotoSettings, Bool?>
    ) -> Binding<Bool> {
        Binding(
            get: { store.settings[keyPath: keyPath] ?? false },
            set: { newValue in
                var next = store.settings
                next[keyPath: keyPath] = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }

    private func splitBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: {
                guard let splits = store.settings.cascadeSplitPositions,
                      splits.count == 3 else { return [0.25, 0.5, 0.75][index] }
                return Double(splits[index])
            },
            set: { newValue in
                var next = store.settings
                var splits = next.cascadeSplitPositions ?? [0.25, 0.5, 0.75]
                guard splits.count == 3 else { return }
                splits[index] = Float(newValue)
                // Keep the splits ascending: a split may not cross its neighbours.
                if index > 0 { splits[index] = max(splits[index], splits[index - 1] + 0.01) }
                if index < 2 { splits[index] = min(splits[index], splits[index + 1] - 0.01) }
                next.cascadeSplitPositions = splits
                store.update(next)
                onChange?(next)
            }
        )
    }

    // MARK: - Stepper bindings + labels

    private var focusBinding: Binding<Double> { optionalDoubleBinding(\.focusDistance, unset: 0) }
    private var focusLabel: String { store.settings.focusDistance.map { String(format: "%.1f m", $0) } ?? "unset" }
    private var cocBinding: Binding<Double> { optionalDoubleBinding(\.cocScale, unset: 0) }
    private var cocLabel: String { store.settings.cocScale.map { String(format: "%.1f", $0) } ?? "unset" }
    private var apertureBinding: Binding<Double> { optionalDoubleBinding(\.maxApertureDiameter, unset: 0.1) }
    private var apertureLabel: String { store.settings.maxApertureDiameter.map { String(format: "%.1f", $0) } ?? "unset" }
    private var ringBinding: Binding<Int> { optionalIntBinding(\.ringCount, unset: 1) }
    private var ringLabel: String { store.settings.ringCount.map { String($0) } ?? "unset" }
    private var maxCocBinding: Binding<Double> { optionalDoubleBinding(\.maxCoc, unset: 0) }
    private var maxCocLabel: String { store.settings.maxCoc.map { String(format: "%.1f", $0) } ?? "unset" }

    private var starburstBinding: Binding<Bool> { optionalBoolBinding(\.lensFlareStarburst) }
    private var ghostCountBinding: Binding<Int> { optionalIntBinding(\.lensFlareGhostCount, unset: 0) }
    private var ghostCountLabel: String { store.settings.lensFlareGhostCount.map { String($0) } ?? "unset" }
    private var ghostSpacingBinding: Binding<Double> { optionalDoubleBinding(\.lensFlareGhostSpacing, unset: 0) }
    private var ghostSpacingLabel: String { store.settings.lensFlareGhostSpacing.map { String(format: "%.2f", $0) } ?? "unset" }
    private var haloThicknessBinding: Binding<Double> { optionalDoubleBinding(\.lensFlareHaloThickness, unset: 0) }
    private var haloThicknessLabel: String { store.settings.lensFlareHaloThickness.map { String(format: "%.2f", $0) } ?? "unset" }
    private var haloRadiusBinding: Binding<Double> { optionalDoubleBinding(\.lensFlareHaloRadius, unset: 0) }
    private var haloRadiusLabel: String { store.settings.lensFlareHaloRadius.map { String(format: "%.2f", $0) } ?? "unset" }
    private var haloThresholdBinding: Binding<Double> { optionalDoubleBinding(\.lensFlareHaloThreshold, unset: 0) }
    private var haloThresholdLabel: String { store.settings.lensFlareHaloThreshold.map { String(format: "%.2f", $0) } ?? "unset" }
    private var chromaticBinding: Binding<Double> { optionalDoubleBinding(\.lensFlareChromaticAberration, unset: 0) }
    private var chromaticLabel: String { store.settings.lensFlareChromaticAberration.map { String(format: "%.2f", $0) } ?? "unset" }

    private var midPointBinding: Binding<Double> { optionalDoubleBinding(\.vignetteMidPoint, unset: 0) }
    private var midPointLabel: String { store.settings.vignetteMidPoint.map { String(format: "%.2f", $0) } ?? "unset" }
    private var roundnessBinding: Binding<Double> { optionalDoubleBinding(\.vignetteRoundness, unset: 0) }
    private var roundnessLabel: String { store.settings.vignetteRoundness.map { String(format: "%.2f", $0) } ?? "unset" }
    private var featherBinding: Binding<Double> { optionalDoubleBinding(\.vignetteFeather, unset: 0) }
    private var featherLabel: String { store.settings.vignetteFeather.map { String(format: "%.2f", $0) } ?? "unset" }

    private var blurBinding: Binding<Double> { optionalDoubleBinding(\.motionBlurStrength, unset: 0) }
    private var blurLabel: String { store.settings.motionBlurStrength.map { String(format: "%.2f", $0) } ?? "unset" }

    private var shadowFarBinding: Binding<Double> { optionalDoubleBinding(\.shadowFar, unset: 1) }
    private var shadowFarLabel: String { store.settings.shadowFar.map { String(format: "%.0f m", $0) } ?? "unset" }
    private var split1Binding: Binding<Double> { splitBinding(0) }
    private var split1Label: String { store.settings.cascadeSplitPositions.map { String(format: "%.2f", $0[0]) } ?? "unset" }
    private var split2Binding: Binding<Double> { splitBinding(1) }
    private var split2Label: String { store.settings.cascadeSplitPositions.map { String(format: "%.2f", $0[1]) } ?? "unset" }
    private var split3Binding: Binding<Double> { splitBinding(2) }
    private var split3Label: String { store.settings.cascadeSplitPositions.map { String(format: "%.2f", $0[2]) } ?? "unset" }
}

// MARK: - Cinematic look (mirror cycle 417, Android 087c87c7)
//
// Pure Swift translation of the Android CinematicLook core
// contract: photo-look presets, tone-mapper curve, studio
// backdrop, defaults, resolve clamps, circle of confusion,
// and the >0.02 active thresholds. No SwiftUI, no Filament
// calls here — the macOS shell (Settings-window pane /
// menu-bar commands, mouse + keyboard, multi-window desktop
// parameters; not an iOS copy) binds pickers and steppers to
// `MacCinematicLookSettings`, persists it, and feeds the
// resolved values to Filament-on-Metal ColorGrading /
// DepthOfFieldOptions. That live wiring is catch-up, not
// claimed here; Apple proof pending (no Xcode on this VM).
//
// Preset tuple order is (exposure, contrast, saturation,
// temperature). Resolve combines preset with the manual
// controls — exposure/temperature add, contrast/saturation
// multiply — then clamps; Neutral is the identity, so the
// defaults resolve neutral.

/// Photo-look preset (Android `PhotoLookFilter`).
enum MacPhotoLookFilter: String, CaseIterable, Codable, Equatable {
    case neutral = "NEUTRAL"
    case goldenFilm = "GOLDEN_FILM"
    case noir = "NOIR"
    case cyberNeon = "CYBER_NEON"
    case pastelDream = "PASTEL_DREAM"
    case arcticFrost = "ARCTIC_FROST"

    var label: String {
        switch self {
        case .neutral: return "Neutral"
        case .goldenFilm: return "Golden Film"
        case .noir: return "Noir B&W"
        case .cyberNeon: return "Cyber Neon"
        case .pastelDream: return "Pastel Dream"
        case .arcticFrost: return "Arctic Frost"
        }
    }

    var exposure: Double {
        switch self {
        case .neutral: return 0
        case .goldenFilm: return 0.12
        case .noir: return 0.05
        case .cyberNeon: return 0.08
        case .pastelDream: return 0.22
        case .arcticFrost: return 0.06
        }
    }

    var contrast: Double {
        switch self {
        case .neutral: return 1
        case .goldenFilm: return 1.08
        case .noir: return 1.32
        case .cyberNeon: return 1.20
        case .pastelDream: return 0.90
        case .arcticFrost: return 1.06
        }
    }

    var saturation: Double {
        switch self {
        case .neutral: return 1
        case .goldenFilm: return 1.14
        case .noir: return 0.04
        case .cyberNeon: return 1.38
        case .pastelDream: return 0.86
        case .arcticFrost: return 0.88
        }
    }

    var temperature: Double {
        switch self {
        case .neutral: return 0
        case .goldenFilm: return 0.26
        case .noir: return -0.05
        case .cyberNeon: return -0.18
        case .pastelDream: return 0.10
        case .arcticFrost: return -0.34
        }
    }
}

/// Tone-mapping curve (Android `ToneMapperCurve`).
enum MacToneMapperCurve: String, CaseIterable, Codable, Equatable {
    case neutral = "NEUTRAL"
    case aces = "ACES"
    case filmic = "FILMIC"
    case linear = "LINEAR"

    var label: String {
        switch self {
        case .neutral: return "Neutral"
        case .aces: return "ACES"
        case .filmic: return "Filmic"
        case .linear: return "Linear"
        }
    }
}

/// Studio backdrop (Android `StudioBackdropMode`); tuple
/// order is (isolatesSubject, red, green, blue). WORLD keeps
/// the live scene; the studio modes replace the backdrop.
enum MacStudioBackdropMode: String, CaseIterable, Codable, Equatable {
    case world = "WORLD"
    case studioBlack = "STUDIO_BLACK"
    case studioWhite = "STUDIO_WHITE"
    case chromaGreen = "CHROMA_GREEN"
    case softSlate = "SOFT_SLATE"

    var label: String {
        switch self {
        case .world: return "World"
        case .studioBlack: return "Studio Black"
        case .studioWhite: return "Studio White"
        case .chromaGreen: return "Chroma Green"
        case .softSlate: return "Soft Slate"
        }
    }

    var isolatesSubject: Bool { self != .world }

    var red: Double {
        switch self {
        case .world: return 0
        case .studioBlack: return 0.02
        case .studioWhite: return 0.96
        case .chromaGreen: return 0.02
        case .softSlate: return 0.14
        }
    }

    var green: Double {
        switch self {
        case .world: return 0
        case .studioBlack: return 0.02
        case .studioWhite: return 0.96
        case .chromaGreen: return 0.78
        case .softSlate: return 0.17
        }
    }

    var blue: Double {
        switch self {
        case .world: return 0
        case .studioBlack: return 0.03
        case .studioWhite: return 0.98
        case .chromaGreen: return 0.14
        case .softSlate: return 0.22
        }
    }
}

/// The cinematic-look setup as the macOS shell holds it.
/// Defaults are the Android defaults verbatim: Neutral
/// filter, Neutral curve, exposure 0, contrast 1,
/// saturation 1, temperature 0, depth of field off, focus
/// 4.0 m, f/2.8, subject isolation off, WORLD backdrop.
struct MacCinematicLookSettings: Codable, Equatable {
    var filter: MacPhotoLookFilter = .neutral
    var toneMapper: MacToneMapperCurve = .neutral
    var exposure: Double = 0
    var contrast: Double = 1
    var saturation: Double = 1
    var temperature: Double = 0
    var depthOfFieldEnabled: Bool = false
    /// Focus distance in metres.
    var focusDistance: Double = 4.0
    var fStop: Double = 2.8
    var isolateSubject: Bool = false
    var backdrop: MacStudioBackdropMode = .world

    static let viewerDefaults = MacCinematicLookSettings()

    /// Preset + manual controls, clamped to the Android
    /// resolve ranges. Pure: same input, same output.
    func resolved() -> MacResolvedCinematicLook {
        let exposure = Self.clamp(filter.exposure + self.exposure, -2.5, 2.5)
        let contrast = Self.clamp(filter.contrast * self.contrast, 0.4, 2.0)
        let saturation = Self.clamp(filter.saturation * self.saturation, 0, 2.0)
        let temperature = Self.clamp(filter.temperature + self.temperature, -1, 1)
        let focus = Self.clamp(focusDistance, 0.5, 120)
        let fStop = Self.clamp(self.fStop, 1.4, 16)
        // Circle-of-confusion scale from aperture: f/2.8 = 1.
        let coc = Self.clamp(2.8 / fStop, 0.18, 2.2)
        return MacResolvedCinematicLook(
            filter: filter,
            toneMapper: toneMapper,
            exposure: exposure,
            contrast: contrast,
            saturation: saturation,
            temperature: temperature,
            depthOfFieldEnabled: depthOfFieldEnabled,
            focusDistance: focus,
            fStop: fStop,
            circleOfConfusion: coc,
            isolateSubject: isolateSubject,
            backdrop: backdrop
        )
    }

    static func clamp(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(max(value, lower), upper)
    }
}

/// Resolved cinematic look: what the shell would hand to
/// Filament-on-Metal ColorGrading / DepthOfFieldOptions
/// once the live wiring lands (catch-up, not this chunk).
struct MacResolvedCinematicLook: Equatable {
    var filter: MacPhotoLookFilter
    var toneMapper: MacToneMapperCurve
    var exposure: Double
    var contrast: Double
    var saturation: Double
    var temperature: Double
    var depthOfFieldEnabled: Bool
    var focusDistance: Double
    var fStop: Double
    var circleOfConfusion: Double
    var isolateSubject: Bool
    var backdrop: MacStudioBackdropMode

    /// Active = the resolved value departs from neutral by
    /// more than the Android 0.02 threshold.
    var exposureActive: Bool { abs(exposure) > 0.02 }
    var contrastActive: Bool { abs(contrast - 1) > 0.02 }
    var saturationActive: Bool { abs(saturation - 1) > 0.02 }
    var temperatureActive: Bool { abs(temperature) > 0.02 }
    var colorGradingActive: Bool {
        exposureActive || contrastActive || saturationActive || temperatureActive
    }
    var backdropActive: Bool { backdrop.isolatesSubject }
}

/// Pinned vectors mirroring the Android contract; run from
/// a test target / debug menu on Apple hardware (pinned,
/// not executed on this VM — no Swift toolchain here).
enum MacCinematicLookTestVectors {
    static func checkAll() -> Bool {
        // Defaults resolve neutral.
        let d = MacCinematicLookSettings.viewerDefaults.resolved()
        guard d.filter == .neutral, d.toneMapper == .neutral,
              d.exposure == 0, d.contrast == 1, d.saturation == 1,
              d.temperature == 0, !d.depthOfFieldEnabled,
              d.focusDistance == 4.0, d.fStop == 2.8,
              d.circleOfConfusion == 1, !d.isolateSubject,
              d.backdrop == .world, !d.colorGradingActive,
              !d.backdropActive else { return false }
        // Preset tuples + labels.
        guard MacPhotoLookFilter.allCases.map(\.label) == [
            "Neutral", "Golden Film", "Noir B&W",
            "Cyber Neon", "Pastel Dream", "Arctic Frost",
        ] else { return false }
        let noir = MacCinematicLookSettings(filter: .noir).resolved()
        guard noir.exposure == 0.05, noir.contrast == 1.32,
              noir.saturation == 0.04, noir.temperature == -0.05,
              noir.saturationActive else { return false }
        let golden = MacCinematicLookSettings(filter: .goldenFilm).resolved()
        guard golden.exposure == 0.12, golden.contrast == 1.08,
              golden.saturation == 1.14, golden.temperature == 0.26
        else { return false }
        // Manual controls combine, then clamp.
        var hot = MacCinematicLookSettings()
        hot.exposure = 9; hot.contrast = 9; hot.saturation = 9
        hot.temperature = -9; hot.focusDistance = 999; hot.fStop = 0.5
        let hr = hot.resolved()
        guard hr.exposure == 2.5, hr.contrast == 2.0,
              hr.saturation == 2.0, hr.temperature == -1,
              hr.focusDistance == 120, hr.fStop == 1.4,
              hr.circleOfConfusion == 2.0 else { return false }
        var cold = MacCinematicLookSettings()
        cold.exposure = -9; cold.contrast = 0; cold.saturation = -1
        cold.temperature = 9; cold.focusDistance = 0; cold.fStop = 99
        let cr = cold.resolved()
        guard cr.exposure == -2.5, cr.contrast == 0.4,
              cr.saturation == 0, cr.temperature == 1,
              cr.focusDistance == 0.5, cr.fStop == 16,
              cr.circleOfConfusion == 0.18 else { return false }
        // Active threshold is strictly > 0.02.
        var edge = MacCinematicLookSettings()
        edge.exposure = 0.02
        guard !edge.resolved().exposureActive else { return false }
        edge.exposure = 0.021
        guard edge.resolved().exposureActive else { return false }
        // Backdrops: WORLD keeps scene, studio modes isolate.
        guard !MacStudioBackdropMode.world.isolatesSubject,
              MacStudioBackdropMode.chromaGreen.isolatesSubject,
              MacStudioBackdropMode.chromaGreen.green == 0.78,
              MacStudioBackdropMode.studioWhite.blue == 0.98,
              MacStudioBackdropMode.softSlate.red == 0.14
        else { return false }
        return true
    }
}

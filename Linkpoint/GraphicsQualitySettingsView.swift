import SwiftUI

// MARK: - Graphics Quality settings UI (mirror cycle 116, Android 6bb511b5) — macOS shell side
//
// The trunk's `GraphicsSettingsPanel` (`GraphicsSettingsSection.kt`,
// blob `6c2c1acc`, +625) translated to macOS parameters: a pane
// of the app's Settings window (menu bar, ⌘,) — keyboard-first
// (Tab order, arrow-key steppers, Return commits a typed value,
// Escape closes the Settings window, standard macOS behaviour),
// multi-window desktop conventions, no touch targets, no safe
// areas, no sheets.
//
// The trunk panel's four tabs map onto macOS panes like this
// (D116-8 — no control is duplicated):
//   * General (draw distance, max objects, dynamic resolution,
//     predictive preloading) → this pane, below.
//   * Mesh & Avatars (LOD factor, ARC, GPU skinning) → the LOD
//     pane owns the LOD factor (`LodSettingsView`) and the
//     RenderMode pane owns ARC (`RenderModeSettingsView`); this
//     pane's LOD factor slider is the trunk-mirrored one (see
//     O116.1 — the two panes' defaults differ and a later cycle
//     must pick one source of truth).
//   * Lighting & Shadows (sky IBL, shadow detail/scale, glow) →
//     the Shadows pane and the Glow pane own those controls.
//   * Hardware & XR (VRAM, stereo, IPD, head tracking) → no
//     macOS pane owns VRAM yet; stereo/IPD/head-tracking are
//     not built on macOS (U-68 motion smoothing is display-only
//     in M2). None of that tab is re-built here.
// The Quality & Speed slider, the saved-preset workflow, the
// Battery Saver toggle and the V-Sync section ARE this pane —
// they have no other home on macOS.
//
// The pane sits in the Settings window's GRAPHICS tab, above
// the motion-smoothing sub-section (the M3 note in
// `MotionInterpolation.swift`: "the six renderer rows … arrive
// with the renderer prefs (M3); this section sits below them
// when they do"). `GraphicsQualitySettingsSections` is the
// embeddable sections half; `GraphicsQualitySettingsView` is
// the standalone Form wrapper.
//
// D116-6 — the trunk's save-preset dialog (`AlertDialog` +
// `OutlinedTextField`) becomes an inline name field + Save
// button: no modal dialog on macOS, keyboard-first, and a
// duplicate name is refused with an inline error instead of
// silently overwriting the old preset (the trunk overwrites;
// this shell does not).
//
// What the pane does NOT do: no renderer consumes these values
// yet (no Filament world view, no C-ABI surface for them) —
// the settings persist and the pane edits them, the LOD
// draw-distance precedent. The live V-Sync summary reads the
// real display + power state from `MacDisplayPowerMonitor`,
// but it is a readout until the renderer cycle wires it in.

// MARK: - Sections (embeddable in the Settings GRAPHICS tab Form)

struct GraphicsQualitySettingsSections: View {
    @ObservedObject var store: MacGraphicsQualitySettingsStore

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session once a
    /// consumer exists. Nil until then — the settings still
    /// persist locally without one (the LOD precedent).
    var onChange: ((MacGraphicsQualitySettings) -> Void)? = nil

    @StateObject private var monitor = MacDisplayPowerMonitor()
    @State private var newPresetName = ""
    @State private var saveError: String?

    /// The adaptive-quality adapter for this session: owns the
    /// DeltaFPS controller and the FPS sampling seam (cycle 142).
    /// Held here so the pane's toggle, status line and manual
    /// preset picks all share one controller.
    @StateObject private var adaptiveQuality: MacAdaptiveQualitySessionAdapter

    init(store: MacGraphicsQualitySettingsStore, onChange: ((MacGraphicsQualitySettings) -> Void)? = nil) {
        self.store = store
        self.onChange = onChange
        _adaptiveQuality = StateObject(wrappedValue: MacAdaptiveQualitySessionAdapter(store: store))
        _monitor = StateObject(wrappedValue: MacDisplayPowerMonitor())
        _newPresetName = State(initialValue: "")
        _saveError = State(initialValue: nil)
    }

    private var snapshot: MacGraphicsQualitySnapshot { store.settings.snapshot() }
    private var exactPreset: MacGraphicsPreset? {
        MacWorldRenderOptimization.matchingPreset(snapshot)
    }
    private var sliderLevel: Int {
        MacWorldRenderOptimization.nearestPresetLevel(snapshot)
    }
    private var activeSavedPreset: MacSavedGraphicsPreset? {
        store.savedPresets.first { $0.snapshot.approxEquals(snapshot) }
    }
    private var statusLabel: String {
        if let activeSavedPreset { return "Preset: \(activeSavedPreset.name)" }
        if let exactPreset { return exactPreset.label }
        return "Custom (~\(MacGraphicsPreset.byLevel(sliderLevel).label))"
    }

    private var previewVSyncDecision: MacVSyncDecision {
        MacAdaptiveVSyncController().resolve(
            mode: store.settings.vsyncMode,
            displayRefreshHz: monitor.telemetry.refreshRateHz,
            power: monitor.telemetry.powerState)
    }

    var body: some View {
        Section("Power & frame pacing") {
            Toggle("Battery Saver", isOn: binding(\.batterySaverEnabled))
                .help("Reduces 3D render resolution (50%–72% scale) and caps framerate at 30 FPS.")
            Text(store.settings.batterySaverEnabled
                 ? "Active — 3D resolution reduced (50%–72% scale) and framerate capped at 30 FPS."
                 : "Off — reduces 3D render resolution and caps framerate to 30 FPS for power efficiency.")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("V-Sync mode", selection: vsyncModeBinding) {
                ForEach(MacVSyncMode.allCases, id: \.self) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .help("V-Sync & frame pacing policy. Adaptive balances latency and tearing from the live display rate, power and thermal state, and GPU load.")
            Text("\(store.settings.vsyncMode.summary). Live target: \(previewVSyncDecision.statusBadge) (\(powerLabel)).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Quality and speed (Low to Ultra)") {
            Text(statusLabel)
                .font(.headline)
            Text(exactPreset?.summary
                 ?? "Custom settings — move the slider or pick a tier to apply a standard Second Life quality profile.")
                .font(.caption)
                .foregroundStyle(.secondary)
            CameraFloaterSliderRow(
                label: "Performance vs. quality",
                value: qualitySliderBinding,
                range: 0...6,
                step: 1,
                fractionDigits: 0,
                unit: "",
                help: "Second Life 7-step Quality & Speed slider, Low (0) to Ultra (6). Applying a tier sets draw distance, object cap, LOD, dynamic resolution and the snapshot companions (D116-3: the companions are carried for preset matching, not applied to the Shadows/Glow/LOD panes this cycle)."
            )
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                ForEach(MacGraphicsPreset.allCases, id: \.self) { preset in
                    Button(preset.shortLabel) {
                        store.applyPreset(preset)
                        adaptiveQuality.onUserPreset(level: preset.level)
                        onChange?(store.settings)
                    }
                    .buttonStyle(.bordered)
                    .tint(exactPreset == preset ? .accentColor : nil)
                    .help("\(preset.label): \(preset.summary)")
                }
            }
        }

        Section("Adaptive quality (DeltaFPS)") {
            Toggle("Adaptive quality", isOn: binding(\.adaptiveQualityEnabled))
                .help("Steps the applied quality preset down on sustained low FPS and back up on sustained headroom, never above the preset you picked. Off keeps the preset you picked, always.")
            Text(adaptiveQuality.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Low FPS is below 24, headroom above 55; a level changes only after 6 low samples (drop) or 20 high samples (restore), with a 10-sample cooldown between changes — a single busy frame or teleport spike never flaps the settings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section("Saved graphics presets (\(store.savedPresets.count)/\(MacSavedGraphicsPresetCodec.maxSavedPresets))") {
            HStack {
                TextField("Preset name (e.g. Clubbing, Photo)", text: $newPresetName)
                    .help("Store the current draw distance, LOD, shadows, glow, sky, VRAM, and avatar complexity as a reusable preset.")
                Button("Save") {
                    if store.savePreset(named: newPresetName) {
                        newPresetName = ""
                        saveError = nil
                    } else {
                        saveError = MacSavedGraphicsPresetCodec.sanitizeName(newPresetName).isEmpty
                            ? "Type a preset name first."
                            : "A preset named “\(MacSavedGraphicsPresetCodec.sanitizeName(newPresetName))” already exists — delete it first; saving never silently overwrites one."
                    }
                }
                .disabled(MacSavedGraphicsPresetCodec.sanitizeName(newPresetName).isEmpty)
            }
            if let saveError {
                Text(saveError)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if store.savedPresets.isEmpty {
                Text("Save custom graphics profiles (e.g. Clubbing, Sailing, Photography) to switch in one tap.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.savedPresets, id: \.name) { preset in
                    HStack {
                        Button(preset.name) {
                            store.applySavedPreset(preset)
                            adaptiveQuality.onUserPreset(level: MacWorldRenderOptimization.nearestPresetLevel(preset.snapshot.clamped()))
                            onChange?(store.settings)
                        }
                        .buttonStyle(.bordered)
                        .help("Apply the “\(preset.name)” preset: \(preset.snapshot.drawDistanceMeters) m draw · \(preset.snapshot.maxDrawnObjects) objects · \(preset.snapshot.lodFactor)x LOD.")
                        Spacer()
                        Text(activeSavedPreset?.name == preset.name ? "Active" : "")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button("Delete") {
                            store.deleteSavedPreset(named: preset.name)
                        }
                        .buttonStyle(.bordered)
                        .help("Delete the “\(preset.name)” preset.")
                    }
                }
            }
        }

        Section("Custom graphics settings") {
            CameraFloaterSliderRow(
                label: "Draw distance",
                value: drawDistanceBinding,
                range: Double(MacWorldRenderOptimization.minDrawDistanceMeters)...Double(MacWorldRenderOptimization.maxDrawDistanceMeters),
                step: 1,
                fractionDigits: 0,
                unit: "m",
                help: "Visibility horizon for prims, meshes, and residents (32–512 m, SL standard). This is the trunk-mirrored draw distance (default 128 m); the LOD pane keeps its own viewer-derived draw distance (default 192 m) until a consolidation cycle picks one source of truth (O116.1)."
            )
            CameraFloaterSliderRow(
                label: "Max rendered objects",
                value: maxObjectsBinding,
                range: Double(MacWorldRenderOptimization.minDrawnObjects)...Double(MacWorldRenderOptimization.maxDrawnObjects),
                step: 1,
                fractionDigits: 0,
                unit: "",
                help: "Caps simultaneous visible objects closest to the camera to prevent CPU/GPU stalls (300–2500, default 1000)."
            )
            Toggle("Dynamic resolution scaling", isOn: binding(\.dynamicResolutionEnabled))
                .disabled(store.settings.batterySaverEnabled)
                .help(store.settings.batterySaverEnabled
                      ? "Managed by Battery Saver — 3D render scale capped at 50%–72% and 30 FPS."
                      : "Automatically adjusts GPU render scale under heavy scenes to hold smooth FPS. Off always renders at native viewport resolution.")
            Toggle("Predictive texture preloading", isOn: binding(\.predictiveTexturePreloading))
                .help("Preloads low-res mipmaps (32–128 px) in the expanded frustum before objects enter view. Off loads textures only after objects enter the active viewport. The preloader itself lands with the asset-upload cycle — this toggle persists the preference now (O116.3).")
            Text("Haptic feedback is stored (\(store.settings.hapticFeedbackEnabled ? "on" : "off")) but inert on macOS — there is no haptics hardware path, so the key is persisted only and nothing vibrates (D116-2).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }

        Section {
            Button("Reset Graphics to Recommended (\(MacGraphicsPreset.recommended.label))") {
                store.resetToRecommended()
                adaptiveQuality.onUserPreset(level: MacGraphicsPreset.recommended.level)
                onChange?(store.settings)
            }
            .help("Apply the Mid preset's graphics settings (128 m draw · 1000 objects · 1.25x LOD).")
        } footer: {
            Text("The LOD factor, avatar complexity, shadows, glow, and dynamic sky live in the LOD, RenderMode, Shadows, and Glow panes — this pane does not duplicate them (D116-8). No renderer consumes these values yet: they persist here and the live wiring lands with the renderer cycle. First Xcode build still pending (O85-1).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .onAppear {
            monitor.start()
            monitor.updateAppBatterySaver(store.settings.batterySaverEnabled)
        }
        .onDisappear {
            monitor.stop()
        }
        .onChange(of: store.settings.batterySaverEnabled) { _, newValue in
            monitor.updateAppBatterySaver(newValue)
        }
    }

    private var powerLabel: String {
        var label = "\(Int(monitor.telemetry.refreshRateHz.rounded())) Hz display"
        label += " · "
        label += monitor.telemetry.powerState.isCharging
            ? "Plugged in"
            : "\(monitor.telemetry.powerState.batteryPercent)% battery"
        if monitor.telemetry.powerState.osPowerSaveMode { label += " · Low Power Mode" }
        if monitor.telemetry.powerState.thermalThrottling { label += " · Thermal limit" }
        return label
    }

    private var vsyncModeBinding: Binding<MacVSyncMode> {
        Binding(
            get: { store.settings.vsyncMode },
            set: { newValue in
                var next = store.settings
                next.vsyncModeKey = newValue.key
                store.update(next)
                onChange?(next)
            }
        )
    }

    private var qualitySliderBinding: Binding<Double> {
        Binding(
            get: { Double(sliderLevel) },
            set: { newValue in
                let target = MacGraphicsPreset.byLevel(Int(newValue.rounded()))
                store.applyPreset(target)
                adaptiveQuality.onUserPreset(level: target.level)
                onChange?(store.settings)
            }
        )
    }

    private var drawDistanceBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.drawDistanceMeters) },
            set: { newValue in
                var next = store.settings
                next.drawDistanceMeters = MacGraphicsQualitySettings.clampedDrawDistance(newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }

    private var maxObjectsBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.maxDrawnObjects) },
            set: { newValue in
                var next = store.settings
                next.maxDrawnObjects = MacGraphicsQualitySettings.clampedMaxObjects(newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the store and notifies `onChange` so a live
    /// session can apply the new value at once (the LOD
    /// `binding(_:)` precedent).
    private func binding<Value>(_ keyPath: WritableKeyPath<MacGraphicsQualitySettings, Value>) -> Binding<Value> {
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

// MARK: - Standalone Form wrapper (LOD pane precedent)

struct GraphicsQualitySettingsView: View {
    @ObservedObject var store: MacGraphicsQualitySettingsStore

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session once a
    /// consumer exists. Nil until then — the settings still
    /// persist locally without one.
    var onChange: ((MacGraphicsQualitySettings) -> Void)? = nil

    var body: some View {
        Form {
            GraphicsQualitySettingsSections(store: store, onChange: onChange)
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 560)
    }
}

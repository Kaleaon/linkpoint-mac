import SwiftUI

// MARK: - Quick Prefs window (mirror cycle 344)
//
// The QuickPrefsDrawer third of Android `a60b1d1c`,
// as a macOS desktop panel window: the drawer's five
// sections in the drawer's order (Presence · Movement
// & Controls · Camera Presets · Sky & Lighting ·
// Graphics & Performance), opened from the Window
// menu and from the session screen's panel row. The
// drawer is an in-world tool on Android (a
// `QUICK_PREFS` panel inside WorldScreen, toggled by
// the cockpit-bar "Quick" chip); there is no world
// view on macOS yet, so this window IS the mount now
// and the view is standalone so the future world view
// can embed it (M3). Keyboard-first: native controls
// with automatic Tab order, Return activates the
// focused control, Escape closes the window
// (`.onExitCommand` → dismiss). Every control carries
// the Android drawer's test tag with a `mac_` prefix
// as its accessibility identifier, so the parity
// mapping is auditable row by row.
//
// Wiring (no row owns state it does not already own):
// - Presence chips → `MacPresenceSessionAdapter`
//   (cycle 343). - Movement style + joystick axis
//   chips → `MacMovementControlStore` (cycle 338).
// - Draw Distance, Max Avatar Complexity, Glow,
//   Battery Saver → `MacGraphicsQualitySettingsStore`
//   (the Graphics pane's store — one source of truth,
//   D344-3). - Always Run, hover, sky, camera →
//   `MacQuickPrefsSessionAdapter` (this cycle). -
//   Flight Mode: disabled with its reason (D344-6) —
//   Android's `onToggleFly` has no macOS target yet.

// MARK: - Chip

/// One Quick Prefs chip: a small bordered toggle
/// button, selected state in the accent colour. A
/// Button, not a 48pt touch target — macOS
/// parameters (the presence-window chip precedent).
private struct MacQuickPrefChip: View {
    var label: String
    var selected: Bool
    var identifier: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.12))
                .foregroundStyle(selected ? Color.accentColor : Color.primary)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// One section title, the drawer's `ThemedSectionTitle`
/// translated: a headline label, no icon.
private struct MacQuickPrefsSectionTitle: View {
    var title: String

    var body: some View {
        Text(title)
            .font(.headline)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Window

struct MacQuickPrefsView: View {
    @ObservedObject var movementStore: MacMovementControlStore
    @ObservedObject var graphicsStore: MacGraphicsQualitySettingsStore
    @ObservedObject var presenceAdapter: MacPresenceSessionAdapter
    @ObservedObject var quickPrefsAdapter: MacQuickPrefsSessionAdapter

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !quickPrefsAdapter.isAttached {
                    Text("Not connected — movement, graphics and saved prefs work now; presence, Always Run, hover and sky apply on connect.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                // Presence quick bar (the drawer's
                // `PresenceStatus.entries` chips → the
                // presence adapter; cycle 343 owns the
                // model, this window only drives it).
                MacQuickPrefsSectionTitle(title: "Presence")
                HStack(spacing: 6) {
                    ForEach(MacPresenceStatus.allCases) { status in
                        MacQuickPrefChip(
                            label: status.shortLabel,
                            selected: presenceAdapter.config.status == status,
                            identifier: "mac_quick_prefs_presence_\(status.rawValue.lowercased())"
                        ) {
                            presenceAdapter.setPresenceStatus(status)
                        }
                    }
                }
                .accessibilityIdentifier("mac_quick_prefs_drawer")

                Divider()

                // Movement & Controls (cycle 338's store;
                // the joystick-axis row shows only for the
                // joystick style, as on Android).
                MacQuickPrefsSectionTitle(title: "Movement & Controls")
                HStack(spacing: 6) {
                    ForEach(MacMovementControlStyle.allCases, id: \.self) { style in
                        MacQuickPrefChip(
                            label: style.label,
                            selected: movementStore.movementControlStyle == style,
                            identifier: "mac_quick_prefs_move_\(style.rawValue.lowercased())"
                        ) {
                            movementStore.updateStyle(style)
                        }
                    }
                }
                if movementStore.movementControlStyle == .joystick {
                    HStack(spacing: 6) {
                        ForEach(MacJoystickHorizontalMode.allCases, id: \.self) { mode in
                            MacQuickPrefChip(
                                label: mode.label,
                                selected: movementStore.joystickHorizontalMode == mode,
                                identifier: "mac_quick_prefs_stick_\(mode.rawValue.lowercased())"
                            ) {
                                movementStore.updateMode(mode)
                            }
                        }
                    }
                }

                Toggle("Always Run", isOn: Binding(
                    get: { quickPrefsAdapter.alwaysRun },
                    set: { quickPrefsAdapter.setAlwaysRun($0) }
                ))
                .accessibilityIdentifier("mac_quick_prefs_always_run")

                // Flight Mode (D344-6): the drawer's row,
                // disabled — Android's `onToggleFly` drives
                // a live `fly` state + step jobs in
                // WorldScreen and there is no macOS target
                // for it until the 3D view lands. A toggle
                // that pretended to fly would be faked
                // behaviour.
                Toggle("Flight Mode", isOn: .constant(false))
                    .disabled(true)
                    .accessibilityIdentifier("mac_quick_prefs_fly")
                    .help("Flight needs the 3D world view (M3) — this row shows the drawer's Flight Mode toggle until the world view lands.")

                // Hover Height with 1-tap reset (the
                // drawer's row: "%+.2f m" label, Reset
                // enabled while |h| > 0.004, slider
                // −0.50..+0.50 with the <0.015 snap).
                HStack {
                    Text("Hover Height · \(MacQuickPrefsStore.formatHoverHeight(quickPrefsAdapter.hoverHeight))")
                        .font(.subheadline)
                    Spacer()
                    Button("Reset 0.00m") {
                        quickPrefsAdapter.resetHoverHeight()
                    }
                    .disabled(!MacQuickPrefsStore.hoverResetEnabled(quickPrefsAdapter.hoverHeight))
                    .accessibilityIdentifier("mac_quick_prefs_hover_reset")
                }
                Slider(
                    value: Binding(
                        get: { quickPrefsAdapter.hoverHeight },
                        set: { quickPrefsAdapter.setHoverHeight(MacQuickPrefsStore.snapSliderHoverHeight($0)) }
                    ),
                    in: -0.5...0.5,
                    step: 0.01
                )
                .accessibilityIdentifier("mac_quick_prefs_hover_slider")

                Divider()

                // Camera Presets (D344-8): the drawer's
                // five chips + Reset. The rig request is
                // stored in the adapter; the live drive
                // waits on the 3D view (M3).
                HStack {
                    MacQuickPrefsSectionTitle(title: "Camera Presets")
                    Spacer()
                    Button("Reset") {
                        quickPrefsAdapter.resetCamera()
                    }
                    .accessibilityIdentifier("mac_quick_prefs_cam_reset")
                }
                HStack(spacing: 6) {
                    ForEach(MacQuickCameraPreset.allCases, id: \.self) { preset in
                        MacQuickPrefChip(
                            label: preset.label,
                            selected: quickPrefsAdapter.activeCameraPreset == preset,
                            identifier: "mac_quick_prefs_cam_\(preset.rawValue.lowercased())"
                        ) {
                            quickPrefsAdapter.applyCameraPreset(preset)
                        }
                    }
                }
                Text("\(quickPrefsAdapter.rig.summary) — drives the live camera once the 3D view lands (M3).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Divider()

                // EEP Sky Quick Presets (D344-9): the
                // drawer's five chips. Region clears the
                // fixed sky; the rest stage until the base
                // fixed-environment verbs land (B344-3).
                MacQuickPrefsSectionTitle(title: "Sky & Lighting")
                HStack(spacing: 6) {
                    ForEach(MacQuickSkyPreset.allCases, id: \.self) { preset in
                        MacQuickPrefChip(
                            label: preset.label,
                            selected: quickPrefsAdapter.activeSkyPreset == preset,
                            identifier: "mac_quick_prefs_sky_\(preset.rawValue.lowercased())"
                        ) {
                            quickPrefsAdapter.applySkyPreset(preset)
                        }
                    }
                }
                Text("Sky presets apply on connect — the fixed-environment send waits on the base verbs (B344-3).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Divider()

                // Graphics & Performance (D344-3): the
                // drawer's sliders + toggles, driven
                // through the graphics store so the
                // Graphics pane sees the same values.
                MacQuickPrefsSectionTitle(title: "Graphics & Performance")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Draw Distance · \(Int(graphicsStore.settings.drawDistanceMeters)) m")
                        .font(.subheadline)
                    Slider(
                        value: Binding(
                            get: { graphicsStore.settings.drawDistanceMeters },
                            set: { next in
                                var settings = graphicsStore.settings
                                settings.drawDistanceMeters = MacWorldRenderOptimization.clampDrawDistance(next)
                                graphicsStore.update(settings)
                            }
                        ),
                        in: MacQuickPrefsStore.drawerDrawDistanceRange,
                        step: 1
                    )
                    .accessibilityIdentifier("mac_quick_prefs_draw_distance")
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Max Avatar Complexity · \(MacQuickPrefsStore.formatAvatarComplexity(graphicsStore.settings.maxAvatarComplexity))")
                        .font(.subheadline)
                    Slider(
                        value: Binding(
                            get: { Float(graphicsStore.settings.maxAvatarComplexity) },
                            set: { next in
                                var settings = graphicsStore.settings
                                settings.maxAvatarComplexity = MacQuickPrefsStore.snapAvatarComplexity(next)
                                graphicsStore.update(settings)
                            }
                        ),
                        in: 20_000...350_000,
                        step: 5_000
                    )
                    .accessibilityIdentifier("mac_quick_prefs_max_complexity")
                }
                Toggle("Glow / Bloom", isOn: Binding(
                    get: { graphicsStore.settings.glowOn },
                    set: { next in
                        var settings = graphicsStore.settings
                        settings.glowOn = next
                        graphicsStore.update(settings)
                    }
                ))
                .accessibilityIdentifier("mac_quick_prefs_glow")
                Toggle("Battery Saver (30 FPS)", isOn: Binding(
                    get: { graphicsStore.settings.batterySaverEnabled },
                    set: { next in
                        var settings = graphicsStore.settings
                        settings.batterySaverEnabled = next
                        graphicsStore.update(settings)
                    }
                ))
                .accessibilityIdentifier("mac_quick_prefs_battery_saver")

                Divider()

                Text(quickPrefsAdapter.statusLine)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let lastError = quickPrefsAdapter.lastError {
                    Text(lastError)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(minWidth: 500)
        }
        .onExitCommand { dismiss() }
    }
}

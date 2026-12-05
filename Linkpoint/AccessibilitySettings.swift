import SwiftUI

// MARK: - Accessibility settings pane (U-74, design §14) — macOS shell side
//
// The Settings window's ACCESSIBILITY pane (the thirteenth tab —
// the Windows spec's ninth pill, D-U74-1, in macOS parameters:
// the macOS Settings window is a TabView, not pills). Rows follow
// the Windows spec §2 M2 shape, translated: LIVE rows are editors
// that write through immediately; DISABLED / honest-unavailable
// rows are labelled text, never fake controls.
//
// Row states (spec §9 M2/M3 split, macOS reading in
// `docs/ACCESSIBILITY-MACOS.md`):
// - Text size: LIVE (System / Large / Extra Large; the pane's
//   preview row scales live with the factor — and since mirror
//   cycle 144 the pick ALSO walks every open window at once
//   (`MacUiFontScale`, the pc slice-6 whole-UI walk in macOS
//   parameters: original sizes captured on first walk, no
//   compounding, SYSTEM restores exactly). A stepper walks the
//   same three scales keyboard-first, beside the segmented
//   picker. SwiftUI-native Text keeps its call-site
//   `scaledFontSize(_:)` scaling as the primary path; the walk
//   is the net for AppKit-backed controls.
// - Colourblind preset: LIVE as a stored setting + the cue-swap
//   preview below it (the Okabe-Ito values per cue). No M2 host
//   on macOS renders a cue yet (D-A11Y-3) — the preview IS the
//   live behaviour; the preset applies per cue as its host lands.
// - High contrast: visible-but-DISABLED ("High-contrast theme
//   arrives with the Ktheme mint."). No file is written while
//   disabled.
// - Reduce motion: LIVE (UI half). The Director smoothing gate
//   is the U-66 follow-up (D-A11Y-10), not this pane.
// - Input remapping: the editor section below (LIVE as editor;
//   effect gated on the keyboard movement handler, O-A11Y-3).
// - Comfort field of view: LIVE as editor (Standard only until
//   the narrow value is pinned, G-U74-6); writes the active
//   preset's `fovRadians` via the camera store (D-U74-12).
// - Live captions: honest-unavailable text, NEVER a toggle
//   (D-U74-S5 — no audio tap exists).
// - Screen reader: informational text, no toggle (VoiceOver is
//   an OS setting; the U-60 text client is the screen-reader
//   half).
//
// macOS parameters: a pane of the menu-bar Settings window
// (⌘,) — Tab moves through the controls in order, Return commits
// a typed value, Escape closes the Settings window (standard
// macOS behaviour). No touch targets, no safe areas. Every
// control carries a VoiceOver label + hint (the survey's T2 in
// macOS form — audit, not assertion).

struct AccessibilitySettingsView: View {
    @ObservedObject var store: MacAccessibilitySettingsStore
    /// The appearance store, for the cue-swap preview (the
    /// resolved theme is the adapter the preset recolours
    /// against). Nil in a standalone preview — the preview then
    /// shows the Okabe-Ito values only.
    @ObservedObject var appearanceStore: MacAppearanceStore
    /// The camera preset store, for the comfort-FOV editor (the
    /// select writes the active preset's `fovRadians`). Nil when
    /// the pane is shown without a session model — the row then
    /// shows Standard with the editor disabled.
    @ObservedObject var cameraStore: CameraPresetStore

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session when the
    /// base half lands (`lp_accessibility_set_settings`). Nil
    /// until a session exists — the settings still persist
    /// locally without one.
    var onChange: ((MacAccessibilitySettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Text size") {
                Picker("Text size", selection: binding(\.textScale)) {
                    ForEach(MacAccessibilityTextScale.allCases, id: \.self) { scale in
                        Text(scale.displayName).tag(scale)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Text size")
                .accessibilityHint("System follows no scaling on macOS. Large is 1.25 times, Extra Large is 1.5 times.")
                // Keyboard-first companion to the picker (mirror
                // cycle 144, pc slice 6): the stepper walks the
                // same three scales, so arrow keys step the size
                // without reaching for the pointer; Return commits
                // the pick (the binding writes through at once)
                // and Escape closes the Settings window (standard
                // macOS behaviour). Both controls share the one
                // binding, so they never disagree — and the pick
                // applies live to every open window through the
                // pane's onChange (MacUiFontScale).
                Stepper("Text size step", value: textScaleIndexBinding, in: 0...2, step: 1)
                    .accessibilityLabel("Text size step")
                    .accessibilityHint("Steps through System, Large, Extra Large. Arrow keys change the size.")
                Text("Preview — \(store.settings.textScale.displayName) (\(String(format: "%.2f", store.settings.textScaleFactor))×):")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Kaleaon Resident: hello, world")
                        .font(.system(size: store.settings.scaledFontSize(14)))
                    Text("System: You have entered Linkpoint Test.")
                        .font(.system(size: store.settings.scaledFontSize(12)).italic())
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel("Text size preview at \(store.settings.textScale.displayName)")
            }

            Section("Colourblind preset") {
                Picker("Colourblind preset", selection: binding(\.colourblind)) {
                    ForEach(MacColourblindPreset.allCases, id: \.self) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Colourblind preset")
                .accessibilityHint("Recolours cues with the Okabe-Ito palette. It never filters the screen. The preset applies to each cue as its host lands.")
                ForEach(MacAccessibilityCue.allCases.filter { $0.milestone == "M2" }, id: \.self) { cue in
                    HStack {
                        Circle()
                            .fill(Color(macRGB: MacAccessibilityCueColors.color(
                                for: cue, preset: store.settings.colourblind, theme: appearanceStore.resolved)))
                            .frame(width: 14, height: 14)
                        Text(cuePreviewLabel(cue))
                        Spacer()
                        Text(cue.redundancy)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("\(cuePreviewLabel(cue)), \(cue.redundancy)")
                }
                Text("Cues are never colour-only: the shape or label carries the meaning with colour removed. Radar, voice and name-tag cues take the preset when their hosts land (M3/M4).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("High contrast") {
                Toggle("High contrast", isOn: .constant(false))
                    .disabled(true)
                    .accessibilityLabel("High contrast, unavailable")
                    .accessibilityHint("High-contrast theme arrives with the Ktheme mint.")
                Text("High-contrast theme arrives with the Ktheme mint.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Motion") {
                Toggle("Reduce motion", isOn: binding(\.reduceMotion))
                    .help("When on, shell UI transitions become crossfades — no parallax, no camera bob. Interaction feedback is kept. The E-3 light fade is unchanged (it is a light, not UI motion).")
                    .accessibilityLabel("Reduce motion")
                    .accessibilityHint("On: UI transitions become crossfades. Off: full motion.")
            }

            MacRemapEditorView(store: remapStore)

            Section("Comfort field of view") {
                Picker("Comfort field of view", selection: comfortFovBinding) {
                    Text("Standard (60°)").tag(MacComfortFov.standard)
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Comfort field of view, Standard only")
                .accessibilityHint("Standard writes 60 degrees into the active camera preset. Narrow is not offered until its value is pinned from the official viewer's camera preset range.")
                Text("Narrow is not offered — its value is unpinned (G-U74-6). The select offers Standard only until the pin lands.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Active preset field of view: \(String(format: "%.1f", cameraStore.settings.activePreset().fovRadians * 180 / .pi))°")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Live captions") {
                Text("Live captions unavailable — the voice engine has no audio tap. System Settings → Accessibility → Hearing → Live Captions covers calls.")
                    .accessibilityLabel("Live captions unavailable. The voice engine has no audio tap. System Live Captions covers calls.")
            }

            Section("Screen reader") {
                Text("Screen reader: VoiceOver reads native SwiftUI controls. For a text-only session, enable Text Mode — the text client is the screen-reader half (U-60).")
                    .accessibilityLabel("Screen reader: VoiceOver reads native controls. Text Mode is the screen-reader half.")
            }

            Section {
                Button("Reset to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore System text size, colourblind off, high contrast off, reduce motion off, captions unavailable.")
                if let account = store.account {
                    Text("Settings for \(account).")
                        .foregroundStyle(.secondary)
                } else {
                    Text("Sign in to keep these settings per account — changes now apply to this launch only.")
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("U-74 accessibility pack (design §14): the in-client half — U-60's text client is the screen-reader half. The first-run offer (text size, colourblind, reduce motion) arrives with U-56 onboarding. Captions stay unavailable until an audio tap is proven; high contrast stays disabled until the Ktheme variant is minted.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 480)
    }

    /// The remap store, owned at the app level (like the other
    /// stores) so its account follows the login. The editor
    /// section reads it directly.
    @ObservedObject var remapStore: MacControllerMappingsStore

    /// The comfort-FOV select: Standard only until the narrow
    /// value is pinned (G-U74-6). Picking Standard writes 60°
    /// into the active preset (D-U74-12 — LIVE as editor, takes
    /// effect in M3 when the 3D view exists).
    private var comfortFovBinding: Binding<MacComfortFov> {
        Binding(
            get: { .standard },
            set: { newValue in
                guard newValue == .standard else { return }
                var preset = cameraStore.settings.activePreset()
                preset.fovRadians = MacCameraPreset.defaultFovRadians
                cameraStore.update(cameraStore.settings.withCustom(preset))
            }
        )
    }

    private func cuePreviewLabel(_ cue: MacAccessibilityCue) -> String {
        switch cue {
        case .chatOtherAvatar: return "Chat name, other avatar"
        case .chatSelf: return "Chat outgoing (self)"
        case .chatObject: return "Chat object (scripted)"
        case .chatSystem: return "Chat system"
        default: return cue.rawValue
        }
    }

    /// The stepper's index into the three scales, in
    /// `MacAccessibilityTextScale.allCases` order (system, large,
    /// extra large). Writes through the same store + onChange as
    /// the picker, so the stepper and the picker stay in sync and
    /// a step applies live to every open window.
    private var textScaleIndexBinding: Binding<Int> {
        Binding(
            get: { MacAccessibilityTextScale.allCases.firstIndex(of: store.settings.textScale) ?? 0 },
            set: { index in
                var next = store.settings
                next.textScale = MacAccessibilityTextScale.allCases[index]
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the settings file and notifies `onChange` so
    /// a live session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacAccessibilitySettings, Value>) -> Binding<Value> {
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

/// Comfort field of view (spec §2.5): Standard is the official
/// `CameraAngle`, 60°; Narrow is the comfort option whose value
/// is an OPEN PIN (G-U74-6) — the select offers Standard only
/// until it lands.
enum MacComfortFov {
    case standard
    case narrow
}

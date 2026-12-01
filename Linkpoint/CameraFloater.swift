import SwiftUI

// MARK: - Camera floater (U-61 follow-up, design §14) — macOS shell side
//
// The camera window (`CameraView`) upgraded to the floater the
// Windows session-160 spec controls (`u61-camera-presets-ui-spec.md`,
// translated to macOS parameters, never copied): zoom + FoV sliders
// as preset editors, Esc = edit-cancel snapping both sliders back
// to the selected preset's saved values, a mode row, and
// keyboard-first Tab order / arrow-key steppers / Return / Escape.
// The window itself is unchanged — its own resizable desktop
// WindowGroup ("camera", Window menu, Ctrl+⌘+C) — the floater is
// the behaviour inside it, not a second window.
//
// What is NOT here: orbit controls (U-66 — the Orbit mode button
// is shown disabled, never a drag); `setCameraParams` /
// `removeCameraParams` (follow-cam, permission-gated, out of
// scope); mouse-drag camera moves (no Filament world view exists
// in the shell yet to drag in); the LEAP transport (the read-out
// in `CameraView` stays the reply shape, not a server).

// MARK: - Slider ranges (OPEN — O-U61-UI-3)
//
// THE single named home for the floater's slider bounds. Both
// ranges are OPEN: the official / Catznip slider ranges are not
// in the pinned sources (Windows spec §12 G15), so the bounds
// below are PLACEHOLDERS that exist only so the Sliders can be
// built at all — they are NOT viewer values and must never be
// quoted as such. The follow-up pins them from Catznip R13 or
// `llfloatercamerapresets.cpp` and changes this one constant.
// The FoV bounds reuse cycle 9's editor stepper range (10...120°,
// already in the tree); the zoom bounds are the placeholder.
// The sliders bind to the preset's own values — moving one edits
// the selected preset's unsaved values in memory only; SAVE
// persists them, Esc discards them (see `CameraPresetEditDraft`).

enum CameraFloaterRanges {
    /// Zoom-fraction slider bounds (placeholder — OPEN, see above).
    static let zoomFraction: ClosedRange<Double> = 0.1...2.0
    /// Field-of-view slider bounds, degrees (placeholder — OPEN,
    /// see above; reuses cycle 9's stepper range).
    static let fovDegrees: ClosedRange<Double> = 10...120
    /// Zoom arrow-key / stepper step.
    static let zoomStep = 0.01
    /// FoV arrow-key / stepper step, degrees.
    static let fovStep = 1.0
}

// MARK: - The edit draft (Esc-cancel lives here, once)

/// One preset being edited in the floater, with the snapshot Esc
/// restores. The draft is a value: the editor owns it, the model
/// never sees it until Save — moving a slider edits the draft
/// only, never the store and never the file.
///
/// Esc semantics (the Catznip snap, kept as edit-cancel): `cancel()`
/// restores the preset, name and FoV the editor opened with, so
/// both sliders snap back to the selected preset's saved values
/// and nothing is written to the file. Selecting another preset
/// discards unsaved edits the same way — the parent replaces the
/// draft with a fresh one, whose snapshot is the newly selected
/// preset. Saving a draft built from a built-in under the same
/// name replaces that built-in until reset (the official Save
/// floater permits it; `resetCameraPresets` restores it).
struct CameraPresetEditDraft {
    /// The preset under edit (camera/focus offsets, zoom fraction,
    /// offset scale; FoV lives in `fovDegrees` until save).
    var preset: MacCameraPreset
    /// The name as typed (trimmed on save).
    var name: String
    /// Field of view under edit, degrees — the sliders and the
    /// label work in degrees; the stored value is radians (no
    /// degree-round-trip loss: the slider writes radians via
    /// `buildPreset()`, the label renders degrees).
    var fovDegrees: Double

    /// The preset / name / FoV the editor opened with — the
    /// Esc target. Captured once, in `init`, never re-saved.
    private var savedPreset: MacCameraPreset
    private var savedName: String
    private var savedFovDegrees: Double

    init(preset: MacCameraPreset, name: String) {
        self.preset = preset
        self.name = name
        self.fovDegrees = Double(preset.fovRadians) * 180 / .pi
        self.savedPreset = preset
        self.savedName = name
        self.savedFovDegrees = self.fovDegrees
    }

    /// Discard the unsaved edits: snap the draft back to the
    /// preset the editor opened with. Writes nothing.
    mutating func cancel() {
        preset = savedPreset
        name = savedName
        fovDegrees = savedFovDegrees
    }

    /// The preset to save: the draft's values with the typed name
    /// (trimmed) and the FoV converted back to radians.
    func buildPreset() -> MacCameraPreset {
        var out = preset
        out.name = name.trimmingCharacters(in: .whitespaces)
        out.fovRadians = Float(fovDegrees * .pi / 180)
        return out
    }

    /// The preset the editor opened with (for the delete guard:
    /// only a custom of the draft's saved name can be deleted).
    var savedNameForDelete: String { savedName }
}

// MARK: - One slider row (slider + numeric field + stepper)

/// One floater slider row: a Slider, a numeric field (Return
/// commits the typed value), and a Stepper — all three bound to
/// the same value, so the keyboard-first path works three ways:
/// Tab to the slider and use the arrow keys, Tab to the field and
/// type a number + Return, or Tab to the stepper and use the
/// arrow keys. The Slider's step is the arrow-key step.
/// `fractionDigits` is the display precision (zoom 3 decimals,
/// FoV 1 decimal degree).
struct CameraFloaterSliderRow: View {
    var label: String
    var value: Binding<Double>
    var range: ClosedRange<Double>
    var step: Double
    var fractionDigits: Int
    var unit: String
    var help: String

    var body: some View {
        HStack {
            Text(label)
                .frame(width: 110, alignment: .leading)
            Slider(value: value, in: range, step: step)
                .help(help + " Arrow keys step it when the slider is focused.")
            TextField(label, value: value, format: .number.precision(.fractionLength(fractionDigits)))
                .frame(width: 70)
                .multilineTextAlignment(.trailing)
                .help("Type a value and press Return to commit it.")
            Text(unit)
                .frame(width: 14, alignment: .leading)
                .foregroundStyle(.secondary)
            Stepper("", value: value, in: range, step: step)
                .labelsHidden()
                .help("Step \(label) with the arrow keys when the stepper is focused.")
        }
    }
}

// MARK: - Mode row

/// The camera mode row: the current mode from the live state
/// ("—" until a session is attached — no mode is ever guessed),
/// plus the mode switcher. Only Third Person can be switched to
/// from the floater — it applies the active preset against the
/// live session. Mouselook and Flycam need the 3D view (M3), so
/// they stay disabled with the honest line; Orbit is U-66's job
/// and its button stays disabled until the controller exists.
/// Mode switching publishes a full `CameraState` in M3; this row
/// never presents a disabled mode as available.
struct CameraModeRow: View {
    /// The live mode, or nil while no session is attached.
    var mode: MacCameraMode?
    var isConnected: Bool
    var onApplyActivePreset: () -> Void

    var body: some View {
        Group {
            Text("Mode")
                .font(.headline)
            HStack {
                Text(mode.map { macCameraModeName($0) } ?? "—")
                    .font(.body.monospaced())
                    .help(mode == nil ? "No session connected — the mode is unknown, never guessed." : "The camera mode the live session reports.")
                Spacer()
                Button("Third person") {
                    onApplyActivePreset()
                }
                .disabled(!isConnected)
                .help("Apply the active preset — the preset-resolvable mode.")
                Button("Mouselook") {}
                    .disabled(true)
                    .help("Mouselook needs the 3D view (M3).")
                Button("Flycam") {}
                    .disabled(true)
                    .help("Flycam needs the 3D view (M3).")
                Button("Orbit") {}
                    .disabled(true)
                    .help("Orbit is U-66 — the controller does not exist yet.")
            }
            Text("Selecting a preset edits it; Apply makes it active. Mouselook is a mode, not a preset (D56.4).")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// The mode name as the floater shows it. Shared with the
/// read-out in `CameraView` so the two never disagree.
func macCameraModeName(_ mode: MacCameraMode) -> String {
    switch mode {
    case .thirdPerson: return "Third person"
    case .mouselook: return "Mouselook (first person)"
    case .flycam: return "Flycam"
    case .orbit: return "Orbit (controller is U-66's job)"
    }
}

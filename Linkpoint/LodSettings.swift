import Foundation
import Observation
import SwiftUI

// MARK: - Mesh LOD settings (LOD UI, design §6 + lod-ui-spec.md §3) — macOS shell side
//
// The Settings LOD section (SETTINGS · 4030) translated to macOS
// parameters from the Windows session-167 spec
// (`lod-ui-spec.md`, session 167, COMPLETE ~23:45 CST Nov 30,
// 2026) — translation, never a copy: a pane of the app's
// Settings window (menu bar, ⌘,), mouse + keyboard first, Tab
// order / arrow-key steppers / Return commits a typed value /
// Escape closes the Settings window (standard macOS behaviour,
// same claim as the animesh pane). No touch targets, no safe
// areas, no sheets — a resizable desktop window pane.
//
// The three viewer LOD prefs the design §6 names, with their
// honest state:
//   * `lodFactor` — RenderVolumeLODFactor, LIVE: slider
//     0.01–4.0, default 1.0, RESET restores 1.0. The 4.0 cap is
//     a Linkpoint choice — MAX_LOD_FACTOR is UNPINNED
//     (O-LOD-UI-1) — and is labelled as such, never as viewer
//     parity. Takes effect immediately: the shell pushes it
//     into the session adapter (`MacMeshLodAdapter.lodFactor`);
//     the C-ABI call `lp_set_lod_factor` (§6.3 of the spec) is
//     the seam that makes it settable on the renderer once the
//     C-ABI surface lands — until then the adapter is the
//     renderer half.
//   * Avatar LOD factor — DISABLED: shown at the viewer
//     default 0.5 with the honest line "Avatar LOD is not
//     modelled yet". It is NOT wired to the mesh lodFactor
//     (separate viewer prefs, separate defaults 0.5 vs 1.0)
//     and NOT persisted — persisting a value for a control
//     that cannot take effect would be a stale pref waiting
//     to surprise a user later (spec §7).
//   * Draw distance — LIVE: slider 16–512 m, default 192 (the
//     trunk's MAX_DISTANCE). It is NOT lodFactor (K-LOD-2):
//     draw distance removes objects, lodFactor degrades them —
//     the two sliders sit adjacent with that distinction in
//     their help lines. Help line: "Distance cull only —
//     frustum culling is a later chunk" (the trunk culls by
//     distance only, no AABB test).
//   * `showLodDebug` — the LOD debug overlay toggle, default
//     OFF. One value, two controls: this pane and the View
//     menu toggle the same store. Telemetry verbosity does NOT
//     toggle the overlay — the two are independent (spec §4.1).
//
// What the section does NOT contain (spec §3.4): no Quality
// Preset (the viewer has no single preset that sets
// lodFactor), no texture-discards control (the eviction
// chunk's domain), no per-object LOD override (no viewer
// surface for it).
//
// Persistence — SCOPE UNDECIDED (O-LOD-UI-4): whether these
// prefs are per-machine or per-account is undecided, and this
// file does NOT decide it. The interim home is UserDefaults
// (per-machine, the macOS shell settings store — the animesh
// precedent in this tree), behind the single `LodSettingsStore`
// seam, so the claim session can move the store to the
// per-account file if Joe decides per-account, without
// touching the pane. The keys are the spec §7 keys.

/// The mesh LOD settings as the macOS shell holds them.
/// `avatarLodFactor` is deliberately NOT a field: the avatar
/// factor is shown, never stored, never wired (see above).
struct MacLodSettings: Equatable {
    /// `RenderVolumeLODFactor` — the multiplier on
    /// (lodFactor × radius) / distance. Viewer default 1.0.
    var lodFactor: Float = MacLodSettings.defaultLodFactor
    /// Draw distance in metres — the trunk's distance cull.
    /// Default 192 (the trunk's MAX_DISTANCE).
    var drawDistance: Int = MacLodSettings.defaultDrawDistance
    /// Show the LOD debug overlay on the 3D view. Default off.
    var showLodDebug: Bool = false

    static let viewerDefaults = MacLodSettings()

    /// `RenderVolumeLODFactor` default (`settings.xml:10294`).
    static let defaultLodFactor: Float = MacMeshLod.defaultLodFactor
    /// Minimum `RenderVolumeLODFactor` (`llappviewer.cpp:570`).
    static let minimumLodFactor: Float = MacMeshLod.minimumLodFactor
    /// Slider cap — a LINKPOINT CHOICE, not viewer parity:
    /// MAX_LOD_FACTOR is unpinned (O-LOD-UI-1). Until it is
    /// pinned, the slider caps at 4.0 and the pane labels the
    /// cap as ours.
    static let maximumLodFactor: Float = 4.0
    /// The lodFactor slider range (0.01–4.0).
    static let lodFactorRange: ClosedRange<Double> = 0.01...4.0
    /// Arrow-key / stepper step for the lodFactor slider.
    static let lodFactorStep = 0.01

    /// The avatar LOD factor as SHOWN (never stored, never
    /// wired): the viewer's `RenderAvatarLODFactor` default
    /// 0.5. The control is disabled until the avatar-LOD
    /// resolver chunk exists (spec §3.2, G-LOD-5).
    static let avatarLodFactorDisplay: Float = 0.5

    /// Draw-distance default: the trunk's MAX_DISTANCE, 192 m.
    static let defaultDrawDistance = 192
    /// Draw-distance slider range in metres — a Linkpoint
    /// choice until the viewer's draw-distance pref is pinned
    /// (G-LOD-9).
    static let drawDistanceRange: ClosedRange<Double> = 16...512
    /// Arrow-key / stepper step for the draw-distance slider.
    static let drawDistanceStep = 1.0

    /// Clamp a lodFactor to the slider range (the viewer's
    /// lower clamp 0.01, the Linkpoint upper cap 4.0). The
    /// slider enforces the range; a typed value is clamped
    /// here so it can never escape it.
    static func clampedLodFactor(_ value: Double) -> Float {
        Float(min(max(value, lodFactorRange.lowerBound), lodFactorRange.upperBound))
    }

    /// Clamp a draw distance to the slider range, in whole
    /// metres.
    static func clampedDrawDistance(_ value: Double) -> Int {
        Int(min(max(value.rounded(), drawDistanceRange.lowerBound), drawDistanceRange.upperBound))
    }
}

// MARK: - Persistence (UserDefaults, interim — see the O-LOD-UI-4 note above)

/// Owns the mesh LOD settings: loads the stored settings (or
/// the viewer defaults when nothing is stored), persists every
/// change. The store is deliberately UserDefaults, not a
/// per-account file: the LOD factor is a rendering pref, and
/// its per-machine vs per-account scope is UNDECIDED
/// (O-LOD-UI-4) — UserDefaults is the interim per-machine
/// home, and the store is the one seam that moves if Joe
/// decides per-account. The avatar factor has NO key here:
/// it is never persisted (spec §7).
@MainActor
@Observable
final class LodSettingsStore {
    private(set) var settings: MacLodSettings

    private let defaults: UserDefaults
    private static let lodFactorKey = "linkpoint.renderVolumeLodFactor"
    private static let drawDistanceKey = "linkpoint.drawDistance"
    private static let showLodDebugKey = "linkpoint.showLodDebug"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.load(from: defaults)
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window and the View menu; the
    /// session cycle picks the new value up on the next apply
    /// (see `LodSettingsView.onChange`).
    func update(_ newValue: MacLodSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer defaults, persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    /// Restore just the LOD factor to 1.0, persisted — the
    /// pane's RESET button.
    func resetLodFactor() {
        var next = settings
        next.lodFactor = MacLodSettings.defaultLodFactor
        update(next)
    }

    private static func load(from defaults: UserDefaults) -> MacLodSettings {
        var settings = MacLodSettings.viewerDefaults
        if defaults.object(forKey: lodFactorKey) != nil {
            settings.lodFactor = MacLodSettings.clampedLodFactor(Double(defaults.float(forKey: lodFactorKey)))
        }
        if defaults.object(forKey: drawDistanceKey) != nil {
            settings.drawDistance = MacLodSettings.clampedDrawDistance(Double(defaults.integer(forKey: drawDistanceKey)))
        }
        if defaults.object(forKey: showLodDebugKey) != nil {
            settings.showLodDebug = defaults.bool(forKey: showLodDebugKey)
        }
        return settings
    }

    private func save() {
        defaults.set(settings.lodFactor, forKey: Self.lodFactorKey)
        defaults.set(settings.drawDistance, forKey: Self.drawDistanceKey)
        defaults.set(settings.showLodDebug, forKey: Self.showLodDebugKey)
    }
}

// MARK: - Settings UI (menu-bar Settings window pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window —
// Tab moves through the controls in order, the sliders take
// arrow keys, Return commits a typed number, Escape closes
// the Settings window (standard macOS behaviour). The lodFactor
// and draw-distance rows reuse `CameraFloaterSliderRow`
// (slider + numeric field + stepper on one binding), so the
// keyboard-first path works three ways. No touch targets, no
// safe areas, no sheets — a resizable desktop window pane.

struct LodSettingsView: View {
    var store: LodSettingsStore

    /// Called after every change so the session cycle can push
    /// the new settings into the connected session. Nil until
    /// a session exists — the settings still persist locally
    /// without one. Today the only live consumer is the
    /// session LOD adapter's `lodFactor` (the Prefs wiring
    /// follow-up from cycle 13); draw distance and the overlay
    /// toggle wait on the world view / the C-ABI surface
    /// (spec §6), so their onChange is a no-op until then.
    var onChange: ((MacLodSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Level of detail (mesh)") {
                CameraFloaterSliderRow(
                    label: "LOD factor",
                    value: lodFactorBinding,
                    range: MacLodSettings.lodFactorRange,
                    step: MacLodSettings.lodFactorStep,
                    fractionDigits: 2,
                    unit: "",
                    help: "RenderVolumeLODFactor — the multiplier on (lodFactor × radius) / distance. Raising it holds higher LODs farther away. The 4.0 cap is a Linkpoint choice, not viewer parity (MAX_LOD_FACTOR is unpinned)."
                )
                Button("Reset LOD factor to 1.0") {
                    store.resetLodFactor()
                    onChange?(store.settings)
                }
                .help("Restore the viewer's RenderVolumeLODFactor default (settings.xml).")
                CameraFloaterSliderRow(
                    label: "Avatar LOD factor",
                    value: .constant(Double(MacLodSettings.avatarLodFactorDisplay)),
                    range: MacLodSettings.lodFactorRange,
                    step: MacLodSettings.lodFactorStep,
                    fractionDigits: 2,
                    unit: "",
                    help: "Avatar LOD is not modelled yet — no avatar LOD resolver exists (design §6)."
                )
                .disabled(true)
                Text("Avatar LOD is not modelled yet — the 0.50 shown is the viewer's RenderAvatarLODFactor default, not a live value. It is not wired to the mesh LOD factor and is not saved.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                CameraFloaterSliderRow(
                    label: "Draw distance",
                    value: drawDistanceBinding,
                    range: MacLodSettings.drawDistanceRange,
                    step: MacLodSettings.drawDistanceStep,
                    fractionDigits: 0,
                    unit: "m",
                    help: "Distance cull only — frustum culling is a later chunk. Objects beyond this distance are not drawn. This is not the LOD factor: draw distance removes objects, the LOD factor degrades them."
                )
                Toggle("Show LOD debug overlay", isOn: binding(\.showLodDebug))
                    .help("Show the mesh LOD debug overlay on the 3D view (MESH LOD). Telemetry verbosity does not turn this overlay on or off — the two are independent.")
            }

            Section {
                Button("Reset LOD settings to viewer defaults") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore LOD factor 1.0, draw distance 192 m, overlay off.")
            } footer: {
                Text("No Filament world view exists in this shell yet, so the overlay has nothing to overlay until the world view lands (M3) — the overlay component exists, and the per-object card shows “No selection” until selection exists. These settings are stored per machine for now; per-machine vs per-account is undecided (O-LOD-UI-4).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 340)
    }

    /// The lodFactor slider binding: the slider works in
    /// Double; the setter clamps to 0.01–4.0 so a typed value
    /// can never escape the range, then writes through to the
    /// store and notifies `onChange`.
    private var lodFactorBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.lodFactor) },
            set: { newValue in
                var next = store.settings
                next.lodFactor = MacLodSettings.clampedLodFactor(newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// The draw-distance slider binding: whole metres, clamped
    /// to 16–512.
    private var drawDistanceBinding: Binding<Double> {
        Binding(
            get: { Double(store.settings.drawDistance) },
            set: { newValue in
                var next = store.settings
                next.drawDistance = MacLodSettings.clampedDrawDistance(newValue)
                store.update(next)
                onChange?(next)
            }
        )
    }

    /// A binding onto one field of the stored settings: writes
    /// through to the store and notifies `onChange` so a live
    /// session can apply the new value at once.
    private func binding<Value>(_ keyPath: WritableKeyPath<MacLodSettings, Value>) -> Binding<Value> {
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

import Foundation
import Observation
import simd
import SwiftUI

// MARK: - Spot shadows (design §6, E-3 remainder) — macOS shell side
//
// A framework-free Swift mirror of the Android trunk's
// `SpotShadow.kt` (`core/src/main/kotlin/app/linkpoint/core/scene/SpotShadow.kt`,
// 86 lines, landed remote main `5c28af5b`, sessions 241/242) +
// the `WorldRenderer.syncLights` spot-shadow half
// (`app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt:103-109,164-168,381-417,431-453`)
// + `Prefs.shadowDetail` (`app/.../viewer/data/Prefs.kt:54-56`),
// translated into macOS parameters. The design §6 passage is the
// authority (NEW-VERSION-DESIGN.md :491 spot-shadow paragraph,
// session-241 trunk mapping); the viewer pins are the same
// pinned official viewer cf58687 the Android chunk read
// (spec-capture browser-task:f45bf288 + raw-read follow-up).
//
// WHAT SPOT SHADOWS ARE (design §6, session 241): the viewer
// allocates exactly 2 spot shadow maps when `RenderShadowDetail`
// > 1 (`allocateShadowBuffer`, `pipeline.cpp:1004–1010`) and
// picks the 2 winners by projected screen pixel area:
// `LLVOVolume::updateSpotLightPriority` (`llvovolume.cpp:3334–3352`)
// scores `mSpotLightPriority = gPipeline.calcPixelArea(pos,
// LLVector3(r,r,r), *camera)`, evaluated at a doubly-offset
// point (`llvovolume.cpp:3342–3350`): `pos = light position +
// (spot direction × r) − (camera at-axis × r)` — first pushed
// forward along the beam by the radius (`:3345–3347`), then
// pulled back along the camera's forward axis by the same
// radius (`:3349–3350`). `getSpotLightPriority` is :3329–3331;
// the update early-returns during cube snapshots (:3336–3339).
//
// THE TRUNK IS FORWARD and the viewer has NO forward-path spot
// shadows (`generateSunShadow` returns if `!sRenderDeferred`,
// `pipeline.cpp:9915`), so this is a deliberate forward
// analogue, not viewer parity: Filament's native shadow-casting
// spot lights (`LightManager.Builder.castShadows`) stand in for
// the viewer's 2 deferred spot maps. The selection rule is
// ported exactly; the sampling (5-tap `pcfSpotShadow`,
// `shadowUtil.glsl:73–95`) and the `PROJECTOR_SHADOW_FADE`
// cross-fade have no Filament analogue — Filament does its own
// PCF, and a slot change snaps (see below).
//
// THE MACOS SHAPE (same as the cycle-19 Filament piece):
// `SpotShadow.swift` selects, `PunctualLightSessionAdapter`
// owns the per-frame call + the session's `shadowDetail`,
// `MacFilamentLightSync` reconciles the winners against the
// engine through `MacFilamentLightBackend`. NO Filament engine
// exists in the shell yet (no world view, no `Engine`, no
// `LightManager`) — the sync is exercised against a test
// backend only, exactly as the cycle-19 piece is.
//
// SLOT CHANGES SNAP (recorded deviation, same as Android):
// Filament 1.53.4 `LightManager` has no `setCastShadows` (only
// `Builder.castShadows`, `LightManager.h:465`), so winning or
// losing one of the 2 spot shadow slots rebuilds the entity —
// tracked in `MacFilamentLightSync.appliedShadow` beside the
// applied spec, the same rebuild as a point↔spot flip. The
// viewer's `PROJECTOR_SHADOW_FADE` cross-fade has no Filament
// analogue. `LightFade` still fades the light's intensity;
// only the shadow appears/disappears with the slot.
//
// CASTERS / RECEIVERS (the world-view chunk's application,
// NOT this chunk — no world view exists yet): prim `Drawn`
// renderables flip to `castShadows(true)` +
// `receiveShadows(true)` (viewer `renderShadow` renders
// prims; all lit surfaces receive via the light map); terrain
// flips to `castShadows(true)` (viewer terrain pool renders
// into shadow maps; `receiveShadows` stays the Filament
// default true); the environment dome (sky/water/clouds/stars)
// stays false/false. The sun is the E-7 chunk, separate:
// the 4-split CSM state landed in mirror cycle 39
// (`SunShadow.swift` — the split resolver + shadow options
// + gate + epsilon, owned by the session adapter); the
// on-screen application still waits on the world view.
// Cost: only the ≤ 2 winning spot entities render shadow maps.
//
// macOS PARAMETERS (translation, never an iOS copy):
// - The selection is per-SESSION, not per-window: one
//   `PunctualLightSessionAdapter` owns one shadow-detail value
//   and one winner set, shared by every world-view window of
//   that session (the same single-set shape as the adapter's
//   faded set). One driving camera per frame (the
//   active/focused world view); multi-window multi-camera
//   selection is a follow-up, not silently modelled.
// - The camera forward axis (`cameraAt`) comes from the world
//   view's lookAt direction — (lookAt target − camera
//   position), normalised — the Android derivation
//   (`WorldRenderer.kt:383`: `(targetX, targetY, targetZ+1) −
//   camPos`, where the target is the orbit target — own avatar
//   position or region point — and +1 m in Z is the lookAt
//   height, `:237,245,250-252`). The adapter takes it as a
//   parameter; it never guesses a camera.
// - The frame callback that drives the per-frame call once the
//   world view lands is CVDisplayLink, not iOS's CADisplayLink;
//   the caller drives it explicitly until then.
// - Threading: this file adds no thread and no actor — the
//   caller owns the thread, exactly as the adapter does.
// - Types are the macOS tree's: `SIMD3<Float>` positions and
//   `Float` scalars (iOS uses `[Double]`).
// - The Settings surface is a pane of the menu-bar Settings
//   window (⌘,) — the iOS app has no menu bar and no Settings
//   window; its shadow UI is a Preferences screen instead.
//   Mouse + keyboard first: Tab moves through the controls in
//   order, arrow keys move between the radio rows, Return
//   commits, Escape closes the Settings window (standard
//   macOS behaviour). No touch targets, no safe areas, no
//   sheets — a resizable desktop window pane, like the rest
//   of the app's settings.
// - The shadow-detail pref is a RENDERING pref: it persists
//   per machine in UserDefaults for now (the LOD precedent,
//   `LodSettings.swift` — per-machine vs per-account scope
//   is UNDECIDED, O-LOD-UI-4, and this file does NOT decide
//   it for shadows either; the store is the one seam that
//   moves if Joe decides per-account). The Android `Prefs`
//   home is global the same way.
//
// FIRST XCODE BUILD items: this file is Foundation + simd +
// SwiftUI only, no bridge — but the module name, the framework
// link, and the `LightManager.Builder.castShadows` spelling
// against the macosArm64/macosX64 framework headers are
// TODO(first-Xcode-build) pins. Nothing here has compiled.
//
// WHAT IS NOT BUILT HERE (by design): no projection texture /
// focus / ambiance (the projector pass is the next chunk —
// the texture id is carried in the spec for it); the
// sun-shadow state itself landed in mirror cycle 39
// (`SunShadow.swift`) — only its on-screen application waits
// on the world view; no `Drawn` /
// terrain / dome cast-receive flip (no world view yet — see
// above); no live session attach (no live `ViewerSession`
// exists in the shell — the adapter is constructed by the
// session cycle when one exists; until then the setting is
// STAGED and persists only, the LOD draw-distance precedent).

/// The viewer allocates exactly 2 spot shadow maps
/// (`pipeline.cpp:1004–1010`).
let macMaxSpotShadows = 2

/// Spot shadows turn on at `RenderShadowDetail` ≥ 2 (viewer
/// `> 1` ≡ `≥ 2`).
let macSpotShadowDetailMin = 2

/// The viewer's `RenderShadowDetail` default
/// (`settings.xml:9461`).
let macShadowDetailDefault = 2

/// The viewer detail levels, under their viewer labels
/// (`settings.xml` UI): 0 None, 1 Sun/Moon, 2 Sun/Moon +
/// Projectors. Level 1 is no longer a no-op: the E-7 sun
/// shadow chunk landed in mirror cycle 39 (`SunShadow.swift`
/// — the 4-split CSM state, owned by the session adapter),
/// though nothing casts on screen until the world view lands.
/// Level 3 (variance shadow mapping,
/// `pipeline.cpp:9555`) is not offered — it is an inference,
/// not a documented level, and the trunk clamps to 0...2.
let macShadowDetailLabels: [Int: String] = [
    0: "None",
    1: "Sun/Moon",
    2: "Sun/Moon + Projectors",
]

// MARK: - Selection

/// Minimum distance clamp for the priority computation — a
/// camera sitting on the evaluation point scores finite
/// instead of infinite (Android `MIN_SHADOW_DISTANCE`).
let macMinShadowDistance: Float = 0.001

/// Projected-area priority of one spot spec as seen from
/// `camera` looking along `cameraAt` (the camera's forward
/// axis, unit length): the `calcPixelArea` score with the
/// constant screen factor divided out, so ranking by this
/// value is ranking by pixel area for a fixed frame.
///
/// The evaluation point is the viewer's doubly-offset point
/// (`llvovolume.cpp:3342–3350`): `position + direction ×
/// radius − cameraAt × radius` — forward along the beam, back
/// along the camera axis. `distance` is clamped to
/// [`macMinShadowDistance`] so a camera sitting on the
/// evaluation point scores finite instead of infinite.
/// Non-spots and radius ≤ 0 score 0 (a point light has no
/// projection frustum to shadow-map; the viewer's 2 maps are
/// spot maps only, `mShadowSpotLight[2]`).
func macSpotShadowPriority(
    spec: MacFilamentLightSpec,
    camera: SIMD3<Float>,
    cameraAt: SIMD3<Float>
) -> Float {
    guard spec.isSpot, spec.radius > 0 else { return 0 }
    let direction = spec.direction ?? SIMD3<Float>(0, 0, -1)
    let eval = spec.position + direction * spec.radius - cameraAt * spec.radius
    let distance = Swift.max(simd_length(eval - camera), macMinShadowDistance)
    let r = spec.radius / distance
    return r * r
}

/// The localIds of the spot lights that cast shadows this
/// frame: spots only, the [`macMaxSpotShadows`] highest
/// priorities, gated on `shadowDetail` ≥
/// [`macSpotShadowDetailMin`]. Ties keep input order (Swift's
/// `sorted(by:)` is stable, matching the viewer's insertion
/// sort in `setupSpotLight`). Empty when the gate is off —
/// level 0 behaves like the viewer with spot maps
/// unallocated; level 1 buys the sun maps only (the E-7 CSM
/// state, `SunShadow.swift` — the spot maps stay
/// unallocated at level 1).
///
/// Point lights never win: the viewer's 2 maps are spot maps
/// only (`mShadowSpotLight[2]`), and a point light has no
/// projection frustum to shadow-map.
func macSelectSpotShadowLights(
    specs: [MacFilamentLightSpec],
    camera: SIMD3<Float>,
    cameraAt: SIMD3<Float>,
    shadowDetail: Int
) -> Set<Int64> {
    guard shadowDetail >= macSpotShadowDetailMin else { return [] }
    let scored = specs.filter { $0.isSpot }.map { spec in
        (spec, macSpotShadowPriority(spec: spec, camera: camera, cameraAt: cameraAt))
    }
    let winners = scored.sorted { $0.1 > $1.1 }.prefix(macMaxSpotShadows)
    return Set(winners.map { $0.0.localId })
}

// MARK: - Settings model

/// The shadow-detail setting as the macOS shell holds it —
/// the viewer's `RenderShadowDetail`, 0...2, default 2.
struct MacShadowDetailSettings: Equatable {
    /// The viewer's `RenderShadowDetail` — 0 None, 1
    /// Sun/Moon, 2 Sun/Moon + Projectors. Default 2 (viewer
    /// default, `settings.xml:9461`).
    var shadowDetail: Int = macShadowDetailDefault

    static let viewerDefaults = MacShadowDetailSettings()

    /// True when spot shadows run (`shadowDetail` ≥ 2).
    var spotShadowsEnabled: Bool {
        shadowDetail >= macSpotShadowDetailMin
    }

    /// True at level 1 — sun/moon shadows only (the E-7 CSM
    /// state, `SunShadow.swift`, landed in mirror cycle 39).
    /// Nothing casts on screen until the world view lands, so
    /// the pane says so rather than letting the row look live.
    var isSunOnlyLevel: Bool {
        shadowDetail == 1
    }

    /// The viewer label for a level (see
    /// [`macShadowDetailLabels`]).
    static func label(for level: Int) -> String {
        macShadowDetailLabels[level] ?? "None"
    }

    /// Clamp a detail level to the offered range (the viewer's
    /// UI offers 0...2; level 3 is not offered — see the
    /// labels note above).
    static func clamped(_ value: Int) -> Int {
        Swift.min(Swift.max(value, 0), 2)
    }
}

// MARK: - Persistence (UserDefaults, interim — see the file header)

/// Owns the shadow-detail setting: loads the stored value (or
/// the viewer default when nothing is stored), persists every
/// change. The store is deliberately UserDefaults, not a
/// per-account file: the shadow detail is a rendering pref,
/// and its per-machine vs per-account scope is UNDECIDED
/// (O-LOD-UI-4) — UserDefaults is the interim per-machine
/// home, and the store is the one seam that moves if Joe
/// decides per-account. The key is the spec §7-style key for
/// this setting.
@MainActor
@Observable
final class MacShadowDetailSettingsStore {
    private(set) var settings: MacShadowDetailSettings

    @ObservationIgnored private let defaults: UserDefaults
    private static let shadowDetailKey = "linkpoint.shadowDetail"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.settings = Self.load(from: defaults)
    }

    /// Replace the settings and persist them immediately.
    /// Called from the Settings window; the session cycle
    /// picks the new value up on the next apply (see
    /// `ShadowDetailSettingsView.onChange`). With no world
    /// view yet the value persists only — nothing casts a
    /// shadow until the world view lands.
    func update(_ newValue: MacShadowDetailSettings) {
        guard newValue != settings else { return }
        settings = newValue
        save()
    }

    /// Back to the viewer default (2), persisted.
    func resetToViewerDefaults() {
        update(.viewerDefaults)
    }

    private static func load(from defaults: UserDefaults) -> MacShadowDetailSettings {
        var settings = MacShadowDetailSettings.viewerDefaults
        if defaults.object(forKey: shadowDetailKey) != nil {
            settings.shadowDetail = MacShadowDetailSettings.clamped(defaults.integer(forKey: shadowDetailKey))
        }
        return settings
    }

    private func save() {
        defaults.set(settings.shadowDetail, forKey: Self.shadowDetailKey)
    }
}

// MARK: - Settings UI (menu-bar Settings window SHADOWS pane, keyboard-first)
//
// macOS parameters: a pane of the app's Settings window —
// Tab moves through the controls in order, the radio group is
// one Tab stop and arrow keys move between the three rows,
// Return commits, Escape closes the Settings window (standard
// macOS behaviour). No touch targets, no safe areas, no sheets
// — a resizable desktop window pane.
//
// The pane is its own tab for now, the LOD precedent (another
// renderer pref with its own tab): the Graphics pane's six
// renderer rows (Draw Distance / Quality / Framerate /
// Complexity / Shadows / Battery) arrive with the renderer
// prefs (M3), and the Shadows row moves into the Graphics
// pane then — this pane does not claim the Graphics pane
// landed. The viewer labels are shown verbatim, never renamed.

struct ShadowDetailSettingsView: View {
    var store: MacShadowDetailSettingsStore

    /// Called after every change so the session cycle can push
    /// the new value into the connected session. Nil until a
    /// session exists — the setting still persists locally
    /// without one. Today there is no live consumer at all (no
    /// world view, no session adapter at app level — the
    /// adapter is constructed by the session cycle when a
    /// session exists), so the onChange is persist-only until
    /// then, the LOD draw-distance precedent.
    var onChange: ((MacShadowDetailSettings) -> Void)? = nil

    var body: some View {
        Form {
            Section("Shadow detail") {
                Picker("Shadow detail", selection: detailBinding) {
                    Text("None").tag(0)
                    Text("Sun/Moon").tag(1)
                    Text("Sun/Moon + Projectors").tag(2)
                }
                .pickerStyle(.radioGroup)
                .help("The viewer's RenderShadowDetail — 0 None, 1 Sun/Moon, 2 Sun/Moon + Projectors. Spot shadows run at level 2.")
                if store.settings.isSunOnlyLevel {
                    Text("Sun/Moon enables the sun shadow maps only — the 4-split CSM state is resolved and held by the session adapter, but nothing casts a shadow on screen until the world view lands. Only level 2 adds the spot shadow maps.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Text("At level 2 the two spot lights with the largest projected screen area cast shadows; every other light stays unshadowed. A light that wins or loses a shadow slot snaps — there is no cross-fade (Filament has no setCastShadows).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Reset shadow detail to viewer default (Sun/Moon + Projectors)") {
                    store.resetToViewerDefaults()
                    onChange?(.viewerDefaults)
                }
                .help("Restore the viewer's RenderShadowDetail default (settings.xml).")
            } footer: {
                Text("No 3D view exists in this shell yet, so nothing casts a shadow until the world view lands — the value is stored, the session adapter holds it, and the prim / terrain / dome cast-receive flips land with the world view. This setting is stored per machine for now; per-machine vs per-account is undecided (O-LOD-UI-4).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 300)
    }

    /// The detail binding: writes through to the store and
    /// notifies `onChange` so a live session can apply the
    /// new value at once. The picker offers exactly 0...2,
    /// so no clamp is needed here — the store clamps any
    /// value read back from storage.
    private var detailBinding: Binding<Int> {
        Binding(
            get: { store.settings.shadowDetail },
            set: { newValue in
                var next = store.settings
                next.shadowDetail = newValue
                store.update(next)
                onChange?(next)
            }
        )
    }
}

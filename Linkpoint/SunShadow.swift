import Foundation
import simd

// MARK: - Sun shadows (design §6, E-7) — macOS shell side
//
// A framework-free Swift mirror of the Android trunk's
// `SunShadow.kt` (`core/src/main/kotlin/app/linkpoint/core/scene/SunShadow.kt`,
// landed remote main `633acd27`, sessions 251/252/253) + the
// `WorldRenderer.syncSunShadows` half
// (`app/src/main/kotlin/app/linkpoint/viewer/world/WorldRenderer.kt:893-928`)
// + `Prefs.shadowDetail`
// (`app/.../viewer/data/Prefs.kt`), translated into macOS
// parameters. The design §6 passage is the authority
// (NEW-VERSION-DESIGN.md §6 E-7 paragraph, session-251 trunk
// mapping); the viewer pins are the same pinned official viewer
// cf58687 the Android chunk read (spec-capture
// browser-task:2ddade9a + the session's own raw read of
// `settings.xml` at the same commit).
//
// WHAT SUN SHADOWS ARE (design §6, session 251): the viewer
// renders 4 sun shadow maps from
// `LLPipeline::generateSunShadow` (`pipeline.cpp:9913–10697`);
// guard `:9915` returns unless deferred AND
// `RenderShadowDetail > 0`. The split distances are computed
// inline (`:10102–10134`, no helper): a per-split power law
// whose exponent varies with the light direction relative to
// the camera axes — NOT a uniform/log blend. This file ports
// the formula exactly; Filament takes the same splits as
// fractions of the camera near→far range
// (`LightManager.ShadowOptions.cascadeSplitPositions`, 1.81
// `LightManager.h:276`, defaults `{0.125, 0.25, 0.50}`), so
// [`macResolveSunShadowSplits`] returns both the viewer's
// absolute clip planes and the fractions Filament consumes.
//
// THE TRUNK IS A FILAMENT CSM, not the viewer's deferred probe:
// one directional sun light carries the viewer's 4-split CSM
// when `shadowDetail ≥ 1`; the moon is free — the sun entity
// direction already follows the scene light direction
// (`MacEnvironmentLight.lightDirection`, sun/moon/black, E-1),
// so the same CSM serves the moon at night. The viewer's
// per-split ortho/perspective fit + visible-point-cloud
// culling + 5-tap PCF + blur passes have no Filament analogue
// (Filament fits its own atlas and does its own PCF).
//
// THE 1.81 PORT (session 253, the traps that matter here):
// - Options apply IN PLACE via `setShadowOptions` on the light
//   instance — the entity rebuild the 1.53.4 chunk needed (no
//   Java `setShadowOptions` there) is gone. The on/off gate is
//   the runtime `setShadowCaster` toggle.
// - Both calls take the light INSTANCE (`getInstance`), not the
//   entity — passing the entity int is the entity-vs-instance
//   bug Joe's crash fix removed. The sync below returns a
//   decision, never a Filament call; the world view's apply
//   step does `getInstance` with a 0-guard, mirroring the
//   trunk's own `sunInst` pattern (`WorldRenderer.kt:893-928`).
// - `ShadowOptions.cascadeSplitPositions` is NOT a public field
//   in 1.81 — it is `setCascadeSplitPositions(float[])`. A field
//   assignment would not compile; the world view's apply step
//   uses the setter. (`mapSize` / `shadowCascades` are public
//   fields.)
// - The hysteresis epsilon survives the port: the viewer
//   recomputes its splits every frame because its 4 maps are
//   separate targets, but the shell applies its Filament
//   options in place, so every option change touches the
//   shadow maps. Fractions move continuously as the camera
//   orbits, so the sync re-applies only when a fraction moved
//   by more than [`macSunSplitApplyEpsilon`].
//
// THE MACOS SHAPE (same as the cycle-19 Filament piece):
// `SunShadow.swift` resolves, `PunctualLightSessionAdapter`
// owns the per-session sync state + the session's
// `shadowDetail`, `MacFilamentLightSync` / the world view
// applies the decision against the engine through the
// backend. NO Filament engine exists in the shell yet (no
// world view, no `Engine`, no `LightManager`) — the sync is
// exercised against the decision only, exactly as the cycle-19
// piece is. The Filament Metal shadow-map application is the
// renderer remainder — specified in
// `docs/E7-SUN-SHADOWS-MACOS.md`, not faked here.
//
// NO WIRE NUMBERS: E-7 has no wire numbers — nothing in this
// file numbers a message, and no trunk wire number is copied
// here. (Standing warning: the trunk's ScriptDialog wire
// numbers are wrong per the master template — F393.1, recorded
// in `docs/SCRIPT-DIALOGS-MACOS.md`. Never reintroduce a trunk
// wire number into this file.)
//
// macOS PARAMETERS (translation, never an iOS copy):
// - The sync is per-SESSION, not per-window: one
//   `PunctualLightSessionAdapter` owns one shadow-detail value
//   and one applied sun-shadow state, shared by every
//   world-view window of that session (the same single-set
//   shape as the adapter's faded set). One driving camera per
//   frame (the active/focused world view); multi-window
//   multi-camera selection is a follow-up, not silently
//   modelled.
// - The camera basis (`cameraUp`, `cameraLeft`) and the
//   viewport size come from the focused world view — the
//   adapter takes them as parameters; it never guesses a
//   camera. The frame/sync callback that drives the per-sync
//   call once the world view lands is CVDisplayLink, not
//   iOS's CADisplayLink; the caller drives it explicitly until
//   then (the environment cadence, ~1/s, like the trunk —
//   `WorldRenderer.kt:864` calls `syncSunShadows` from the
//   environment sync, not per frame).
// - The shadow-detail pref is a RENDERING pref: it persists
//   per machine in UserDefaults for now (the LOD precedent,
//   `LodSettings.swift` — per-machine vs per-account scope is
//   UNDECIDED, O-LOD-UI-4, and this file does NOT decide it
//   for shadows either). The Settings surface is a pane of the
//   menu-bar Settings window (⌘,) — the iOS app has no menu
//   bar and no Settings window; its shadow UI is a
//   Preferences screen instead. Mouse + keyboard first: Tab
//   moves through the controls in order, arrow keys move
//   between the radio rows, Return commits, Escape closes the
//   Settings window (standard macOS behaviour). No touch
//   targets, no safe areas, no sheets — a resizable desktop
//   window pane, like the rest of the app's settings.
// - Types are the macOS tree's: `SIMD3<Float>` directions and
//   `Float` scalars (iOS uses `[Double]`).
// - Threading: this file adds no thread and no actor — the
//   caller owns the thread, exactly as the adapter does. The
//   sync state is written from the UI thread (the Settings
//   pane) and read on the render thread (the environment
//   sync) — the same cross-thread shape as Android
//   `WorldRenderer.shadowDetail`.
//
// FIRST XCODE BUILD items: this file is Foundation + simd only,
// no bridge — but the module name, the framework link, and the
// `setShadowOptions` / `setShadowCaster` spellings against the
// macosArm64/macosX64 framework headers are TODO(first-Xcode-build)
// pins. Nothing here has compiled.
//
// WHAT IS NOT BUILT HERE (by design): no world view, no
// Filament engine, no sun entity, no `Drawn` / terrain / dome
// cast-receive flip (those land with the world view — see the
// audit below); no live session attach (no live `ViewerSession`
// exists in the shell — the adapter is constructed by the
// session cycle when one exists; until then the setting is
// STAGED and persists only, the LOD draw-distance precedent);
// no on-screen look, no bias tuning (Filament defaults until
// on-device tuning — see the defaults below).

/// The viewer allocates exactly 4 sun shadow maps
/// (`pipeline.cpp:981–990`).
let macSunCascades = 4

/// Sun shadows turn on at `RenderShadowDetail` ≥ 1 (viewer
/// `> 0`, guard `pipeline.cpp:9915`).
let macSunShadowDetailMin = 1

/// The viewer's `RenderShadowSplits` default (`settings.xml`,
/// cf58687).
let macShadowSplitsDefault = 3

/// The viewer's `RenderShadowResolutionScale` default
/// (`settings.xml`).
let macShadowResolutionScaleDefault: Float = 1.0

/// The viewer's `RenderShadowSplitExponent` default
/// (`settings.xml`): x = perspective, y = ortho, z =
/// transition rate. With x == y the direction term is inert
/// and every split exponent is `sxp = 3.0`.
let macShadowSplitExponentDefault = SIMD3<Float>(3, 3, 2)

/// First-split transition padding (`pipeline.cpp:10135`,
/// `mV[0] *= 1.25f`).
let macSunFirstSplitPadding: Float = 1.25

/// The trunk's camera near plane (`WorldRenderer.CAMERA_NEAR`),
/// the near/far stand-in for the viewer's visible-AABB inputs
/// (see [`macResolveSunShadowSplits`]).
let macSunCameraNear: Float = 0.1

/// The trunk's camera far plane (`WorldRenderer.CAMERA_FAR`).
let macSunCameraFar: Float = 1100

/// The viewer's `RenderFarClip` default (`settings.xml`),
/// the trunk's far-clip stand-in (`WorldRenderer.LIGHT_FAR_CLIP`).
let macSunLightFarClip: Float = 256

// MARK: - Viewer defaults (settings.xml at cf58687, raw read)
//
// Every E-7 setting the viewer ships, pinned verbatim so a
// future default change is a deliberate edit, not a silent
// behaviour change. Two of them are deliberately NOT in the
// record: there is NO `RenderShadowMapSize` and NO
// `RenderShadowDarkness` in `settings.xml` — do not invent
// them (the capture's structural corrections stand).
//
// Bias is deliberately NOT ported: the viewer's
// `RenderShadowBias −0.002` / `RenderShadowOffset 0.01` are in
// the viewer's shadow-map units and do not map onto Filament's
// world-unit `constantBias` / unitless `normalBias`
// (`ShadowOptions`, `LightManager.h:238–502`); the shell starts
// on the Filament defaults (`constantBias 0.001`,
// `normalBias 1.0`) and tunes on-device. The bias/offset/error
// values below are the record, not an application.

/// The viewer's E-7 settings defaults, as the record (see the
/// section comment above for what is — and is not — applied).
struct MacSunShadowViewerDefaults {
    /// `RenderShadowDetail` — 0 None, 1 Sun/Moon, 2 Sun/Moon +
    /// Projectors. Sun shadows run iff ≥ 1.
    static let shadowDetail = 2
    /// `RenderShadowSplits` — 0–3; the cap rule `j > splits`
    /// means all 4 render at the default.
    static let shadowSplits = 3
    /// `RenderShadowSplitExponent` — (perspective, ortho,
    /// transition rate).
    static let splitExponent = SIMD3<Float>(3, 3, 2)
    /// `RenderShadowResolutionScale`.
    static let resolutionScale: Float = 1.0
    /// `RenderShadowBias` — record only, not applied to
    /// Filament (units do not port).
    static let bias: Float = -0.002
    /// `RenderShadowOffset` — record only, not applied.
    static let offset: Float = 0.01
    /// `RenderShadowBiasError` — record only, not applied.
    static let biasError: Float = -0.007
    /// `RenderShadowOffsetError` — record only, not applied.
    static let offsetError: Float = 0.0
    /// `RenderShadowNoise` — record only, not applied.
    static let noise: Float = -0.0001
    /// `RenderShadowErrorCutoff` — record only (the
    /// ortho/perspective fit has no Filament analogue).
    static let errorCutoff: Float = 5.0
    /// `RenderShadowFOVCutoff` — record only, same reason.
    static let fovCutoff: Float = 0.8
    /// `RenderShadowGaussian` — (x, y, z), record only.
    static let gaussian = SIMD3<Float>(3, 2, 0)
    /// `RenderShadowBlurSize` — record only.
    static let blurSize: Float = 1.4
    /// `RenderShadowBlurSamples` — record only (the viewer
    /// actually uses 7).
    static let blurSamples = 4
    /// `RenderShadowBlurDistFactor` — record only.
    static let blurDistFactor: Float = 0
    /// `RenderShadowProjOffset` — record only.
    static let projOffset: Float = 0.0
    /// `RenderShadowProjExponent` — record only.
    static let projExponent: Float = 0.5
    /// `RenderFarClip` — the far-clip stand-in.
    static let farClip: Float = 256
}

// MARK: - Split resolver

/// The viewer's clip-plane result plus the Filament fractions:
/// [`clipPlanes`] are the 4 absolute far distances
/// (`mSunClipPlanes`, `pipeline.cpp:10102–10137`, first plane
/// already padded ×1.25); [`fractions`] are the first three
/// planes as fractions of (`near`..`far`) for
/// `ShadowOptions.cascadeSplitPositions`; [`near`]/[`far`] are
/// the clamped inputs the fractions were computed against.
struct MacSunSplits: Equatable {
    var clipPlanes: [Float]
    var fractions: [Float]
    var near: Float
    var far: Float
}

/// The viewer's split formula (`pipeline.cpp:10102–10134`)
/// verbatim, with the trunk's camera planes as the near/far
/// inputs (see the file header): `near = clamp(nearClip,
/// 0.01, 4.0)`, `far = min(clamp(farClip, 16, 512),
/// cameraFar)`, `range = far − near`; `da = 1 − max(|lightDir·up|,
/// |lightDir·leftAxis|)` raised to `splitExponent.z`; `sxp =
/// splitExponent.y + (splitExponent.x − splitExponent.y) * da`;
/// plane i is `near + range * ((i+1)/4)^sxp`, and plane 0 is
/// then padded ×1.25. [`lightDir`] is the direction the light
/// travels (the negative of the "direction towards the light"
/// the shell stores in `MacEnvironmentLight.lightDirection`).
/// `da` is coerced to [0, 1]: unit inputs already keep it
/// there, the coerce only guards a non-unit direction against
/// a NaN `pow`.
func macResolveSunShadowSplits(
    nearClip: Float,
    farClip: Float,
    cameraFar: Float,
    splitExponent: SIMD3<Float>,
    lightDir: SIMD3<Float>,
    up: SIMD3<Float>,
    leftAxis: SIMD3<Float>
) -> MacSunSplits {
    let near = Swift.min(Swift.max(nearClip, 0.01), 4.0)
    let far = Swift.min(Swift.min(Swift.max(farClip, 16.0), 512.0), cameraFar)
    let range = far - near
    let da = (1.0 - Swift.max(abs(simd_dot(lightDir, up)), abs(simd_dot(lightDir, leftAxis)))).clamped(to: 0...1)
    let sxp = splitExponent.y + (splitExponent.x - splitExponent.y) * pow(da, splitExponent.z)
    var planes = (0..<macSunCascades).map { i in
        near + range * pow(Float(i + 1) / Float(macSunCascades), sxp)
    }
    planes[0] *= macSunFirstSplitPadding
    let fractions = (0..<(macSunCascades - 1)).map { i in (planes[i] - near) / range }
    return MacSunSplits(clipPlanes: planes, fractions: fractions, near: near, far: far)
}

/// The viewer's shadow-map size (`pipeline.cpp:969–979`):
/// `BlurHappySize(x, scale) = U32(x * scale + 16.0f) & ~0xF` —
/// "must be even to avoid a stripe in the horizontal shadow
/// blur". [`x`] is the render-target dimension, [`scale`] is
/// `RenderShadowResolutionScale` (1.0 at default).
func macBlurHappySize(x: Int, scale: Float) -> Int {
    (Int(Float(x) * scale + 16) & -16)
}

/// Sun shadows run iff `RenderShadowDetail` ≥ 1 (guard,
/// `pipeline.cpp:9915`).
func macSunShadowsEnabled(shadowDetail: Int) -> Bool {
    shadowDetail >= macSunShadowDetailMin
}

/// How many of the 4 splits the viewer renders for a
/// `RenderShadowSplits` value: split `j` is skipped when
/// `j > shadowSplits` (`pipeline.cpp:10196–10197`), so the
/// count is `shadowSplits + 1` clamped to [1, 4] — at the
/// default 3 all four render. The shell always renders 4
/// Filament cascades (the cap is not surfaced in the UI);
/// this is kept for the record and for the mirror shells.
func macSunSplitCount(shadowSplits: Int) -> Int {
    Swift.min(Swift.max(shadowSplits + 1, 1), macSunCascades)
}

// MARK: - Composed options

/// Apply hysteresis for the sun shadow options (a trunk tuning
/// choice, not a viewer value): the viewer recomputes its
/// splits every frame because its 4 maps are separate targets,
/// but the shell applies its Filament options in place
/// (`setShadowOptions`, 1.81), so every option change touches
/// the shadow maps. Fractions move continuously as the camera
/// orbits, so the sync re-applies only when a fraction moved
/// by more than this — small enough that the cascade
/// boundaries stay viewer-faithful, large enough that orbiting
/// does not churn the maps.
let macSunSplitApplyEpsilon: Float = 0.02

/// The Filament-side sun shadow options for one sync: the
/// square shadow-map size and the 4-cascade split fractions.
/// The viewer's sun maps are rectangular
/// (`BlurHappySize(resX) × BlurHappySize(resY)`); Filament
/// takes one square `mapSize`, so the shell uses the larger of
/// the two (a deliberate mapping decision — the wider
/// dimension keeps its resolution, the narrower is
/// oversampled).
struct MacSunShadowOptions: Equatable {
    var mapSize: Int
    var splitFractions: [Float]
}

/// The shell-side resolver: the viewer split fractions for the
/// current camera basis and light direction, plus the map size
/// for the current viewport. [`nearClip`]/[`farClip`] are the
/// trunk's camera-plane stand-ins for the viewer's
/// visible-AABB inputs (see the file header); [`cameraFar`] is
/// the camera far plane. Pure — the sync decides whether the
/// result is worth re-applying (see
/// [`macSunSplitApplyEpsilon`]).
func macResolveSunShadowOptions(
    viewportWidth: Int,
    viewportHeight: Int,
    nearClip: Float,
    farClip: Float,
    cameraFar: Float,
    splitExponent: SIMD3<Float>,
    lightDir: SIMD3<Float>,
    up: SIMD3<Float>,
    leftAxis: SIMD3<Float>,
    resolutionScale: Float = macShadowResolutionScaleDefault
) -> MacSunShadowOptions {
    let splits = macResolveSunShadowSplits(
        nearClip: nearClip, farClip: farClip, cameraFar: cameraFar,
        splitExponent: splitExponent, lightDir: lightDir, up: up, leftAxis: leftAxis)
    let mapSize = Swift.max(
        macBlurHappySize(x: viewportWidth, scale: resolutionScale),
        macBlurHappySize(x: viewportHeight, scale: resolutionScale))
    return MacSunShadowOptions(mapSize: mapSize, splitFractions: splits.fractions)
}

// MARK: - Sync state (the WorldRenderer.syncSunShadows half, minus Filament)
//
// The shell-side sync decision: what the world view's apply
// step does against the engine once it lands. `options` is
// non-nil when the Filament options must be re-applied
// (`setShadowOptions` on the light instance — `getInstance`
// with a 0-guard, never the entity int; `cascadeSplitPositions`
// via its setter, never a field assignment — see the file
// header); `caster` is non-nil when the on/off gate must flip
// (`setShadowCaster` on the same instance). Nil means "no
// change this sync" — the hysteresis gate held, or the value
// already applied. The world view applies the decision on the
// environment cadence (~1/s), like the trunk.

/// One sun-shadow sync decision (see the section comment).
struct MacSunShadowApply: Equatable {
    /// The options to apply, or nil when the applied options
    /// are still current.
    var options: MacSunShadowOptions?
    /// The caster gate to apply, or nil when it already matches.
    var caster: Bool?
}

/// The applied sun-shadow state for one session — owned by
/// `PunctualLightSessionAdapter`, one per session, shared by
/// every world-view window of that session (the same
/// single-set shape as the adapter's faded set).
struct MacSunShadowSync {
    /// The last options applied to the engine, or nil before
    /// the first sync.
    private(set) var appliedOptions: MacSunShadowOptions?
    /// The last caster gate applied, or nil before the first sync.
    private(set) var appliedCaster: Bool?

    /// Resolve the options for this sync and decide what must
    /// change — the trunk's `syncSunShadows` decision, without
    /// the Filament calls. [`lightDirection`] is the direction
    /// TOWARDS the light (`MacEnvironmentLight.lightDirection`
    /// convention); the resolver takes the direction the light
    /// travels, so it is negated here, exactly as the trunk
    /// negates `Lighting.lightDir`. [`cameraUp`] /
    /// [`cameraLeft`] are the focused world view's camera basis
    /// (unit length); [`cameraFar`] is the world view's camera
    /// far plane (trunk 1100). No defaults — a guessed camera
    /// would silently misplace every cascade.
    ///
    /// The caller applies the returned decision through the
    /// backend (see the section comment) and records it via
    /// the returned value — this method does NOT mutate: the
    /// caller owns the thread, and the applied state advances
    /// only when the apply step actually ran. Use
    /// [`record`] after a successful apply, or
    /// [`reset`] on region change / logout.
    func sync(
        viewportWidth: Int,
        viewportHeight: Int,
        lightDirection: SIMD3<Float>,
        cameraUp: SIMD3<Float>,
        cameraLeft: SIMD3<Float>,
        cameraFar: Float,
        shadowDetail: Int
    ) -> MacSunShadowApply {
        let enabled = macSunShadowsEnabled(shadowDetail: shadowDetail)
        let options = macResolveSunShadowOptions(
            viewportWidth: viewportWidth, viewportHeight: viewportHeight,
            nearClip: macSunCameraNear, farClip: macSunLightFarClip, cameraFar: cameraFar,
            splitExponent: macShadowSplitExponentDefault,
            lightDir: -lightDirection, up: cameraUp, leftAxis: cameraLeft)
        let needsOptions: Bool
        if let applied = appliedOptions {
            needsOptions = applied.mapSize != options.mapSize
                || zip(applied.splitFractions, options.splitFractions).contains {
                    abs($0 - $1) > macSunSplitApplyEpsilon
                }
        } else {
            needsOptions = true
        }
        let needsCaster = appliedCaster != enabled
        return MacSunShadowApply(
            options: needsOptions ? options : nil,
            caster: needsCaster ? enabled : nil)
    }

    /// Record a successfully applied decision (call after the
    /// world view's apply step ran — see [`sync`]).
    mutating func record(_ apply: MacSunShadowApply) {
        if let options = apply.options { appliedOptions = options }
        if let caster = apply.caster { appliedCaster = caster }
    }

    /// Forget the applied state (region change / logout) — the
    /// next sync re-applies everything. The session cycle calls
    /// this alongside `PunctualLightSessionAdapter.resetLightFades()`;
    /// a sun shadow never survives into a region it does not
    /// belong to.
    mutating func reset() {
        appliedOptions = nil
        appliedCaster = nil
    }
}

// MARK: - Caster / receiver audit (session 251)
//
// The world-view chunk's application, NOT this chunk — no
// world view exists yet. Recorded here so the flip is a
// lookup, not a re-derivation: prim `Drawn` renderables flip
// to `castShadows(true)` + `receiveShadows(true)` (viewer
// `renderShadow` renders prims; all lit surfaces receive via
// the light map); terrain flips to `castShadows(true)`
// (`receiveShadows` stays the Filament default true); the
// environment dome (sky/water/clouds/stars) stays false/false.
// Water is false/false as landed: the trunk's `buildWater()`
// sets `.castShadows(false).receiveShadows(false)`. (Viewer
// deviation: the viewer DOES receive shadows on water — its
// shader calls `sampleDirectionalShadow` under
// `HAS_SUN_SHADOW` — but the trunk as landed does not, so the
// audit follows the trunk.) Particles cast false (unlit, so
// the receive default is a no-op). HUD never casts and never
// receives (the viewer excludes HUD from `renderShadow`
// entirely).

/// The surfaces the sun-shadow audit covers.
enum MacSunShadowSurface {
    /// A prim (`Drawn` renderable).
    case prim
    /// Terrain.
    case terrain
    /// Water surface.
    case water
    /// Sky dome.
    case sky
    /// Cloud layer.
    case cloud
    /// Star field.
    case star
    /// Sun/moon disc.
    case disc
    /// A particle sprite.
    case particle
    /// HUD (2D overlay, never in the shadow pass).
    case hud
}

/// The cast/receive flags the world view applies for one
/// surface (see the section comment). Filament defaults are
/// `castShadows` false / `receiveShadows` true
/// (`RenderableManager.h:336–348`) — the audit states the
/// explicit value for every surface so the flip never leans
/// on a default.
func macSunShadowCastReceive(for surface: MacSunShadowSurface) -> (cast: Bool, receive: Bool) {
    switch surface {
    case .prim, .terrain:
        return (cast: true, receive: true)
    case .water:
        return (cast: false, receive: false)
    case .sky, .cloud, .star, .disc, .hud:
        return (cast: false, receive: false)
    case .particle:
        return (cast: false, receive: true)
    }
}

// MARK: - Clamping helpers (file-local)
//
// `SunShadow.swift:289` clamps `da` into 0...1. The receiver is a
// Float — `macResolveSunShadowSplits` takes `SIMD3<Float>` directions,
// so `simd_dot` returns Float and `pow(da, splitExponent.z)` needs
// Float — but the cycle-46 record called it a Double, so both
// extensions land here: Float is what :289 needs, Double is the
// F46.2 brief's spelling, kept so the file is covered for either
// type. The tree's other `clamped(to:)` helpers are `private
// extension`s in their own files (Float in `PunctualLight.swift`,
// Double in `WaterGlint.swift`, Float + Int in `Glow.swift`) —
// private extensions in separate files are separate scopes (SE-0169),
// so same-name helpers in different files do not clash; only two
// extensions on one type in the SAME file would.
private extension Float {
    func clamped(to range: ClosedRange<Float>) -> Float {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

private extension Double {
    func clamped(to range: ClosedRange<Double>) -> Double {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

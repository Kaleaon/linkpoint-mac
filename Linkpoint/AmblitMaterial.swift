import Foundation
import simd

// MARK: - Amblit material wiring (design §6, E-6 remainder; mirror cycle 59)
//
// The trunk's session-262 wiring (Kaleaon/Linkpoint-Android remote
// main `f2016b31`, local `4e0e4e8`, COMPLETE ~02:35 CST Dec 2, 2026;
// capture note in the Android goal's
// `hidden_files/amblit-wiring-s262.md`), translated into macOS
// parameters. Authority is design §6; the trunk is the reference
// shape, the viewer pins govern.
//
// Trunk surface wired against (read at local `4e0e4e8` via
// `git show`, never from the dirty working tree):
//   * `Materials.reamblit` (`app/.../world/Materials.kt:438`) —
//     pushes `uAmblitGrey` / `uAmblitLightDir` / `uAmblitWeight`
//     onto every cached lit + lit-masked instance.
//   * `WorldRenderer.syncEnvironment` (`.../WorldRenderer.kt:887`)
//     — calls `reamblit` right after `materials.relight(lighting)`
//     on the ~1/s environment cadence, unconditional on the
//     dynamic-sky IBL flag; the bind resolves from the same sample
//     the EnvironmentRenderer just consumed, so the additive and
//     the IndirectLight intensity share one mix.
//   * `DynamicSH.iblIntensity(ambient, probeScale)`
//     (`core/.../env/DynamicSH.kt:268`) — the Lumiya luminance×4
//     base times the probe weight (`s²` in [0, 1], the raw scale
//     above 1, 0 below 0); upper clamp 4.0; the old 0.05 floor on
//     the RESULT is gone (it would leak probe light at s = 0).
//     The base itself still clamps to [0.05, 4.0] before the
//     probe weight multiplies it.
//   * `DynamicSH.fingerprint(sh, intensity)`
//     (`DynamicSH.kt`, SH quantum 0.002, intensity quantum 0.01)
//     — `IndirectLightManager.update` gains `probeScale`
//     (default 1.0) and `ReflectionsManager.update` fingerprints
//     with the probe-scale-aware intensity, so a probe-scale move
//     rebuilds the IndirectLight and the cubemap skybox on the
//     same sync.
//   * `prim_lit.mat` + `prim_lit_mask.mat` — the three
//     parameters (`uAmblitGrey` float, `uAmblitLightDir` float3,
//     `uAmblitWeight` float — the PRECOMPUTED 1 − s, NOT the raw
//     scale) and the accumulation block after the projector
//     block: `amblitFrag = grey × ambientLightingFactor(normal,
//     lightDir)`, term = `amblitFrag × weight × baseColor/π`,
//     `material.postLightingColor += vec4(term, 0.0)`.
//   * `AmblitMaterialTest` (5 tests) + `DynamicSHTest`
//     `iblIntensityCarriesTheProbeWeight` + the three
//     `resolveBind` tests in `AmblitTest` — all transliterated
//     in the cycle-59 vectors script.
//
// This file is the macOS shell at the stage it is at: there is
// NO Filament engine in the shell yet (no world view, no
// `Engine`, no `MaterialInstance`) and no `.mat` files in this
// repo, so the wiring lands here as the pure per-fragment term
// (`macAmblitTerm`, which reads the material params exactly as
// the shader reads its uniforms) + the bind holder
// (`MacLitAmblitMaterials`, the `Materials.reamblit` half) +
// the IBL-intensity consequence (`macIblIntensity`, the
// `DynamicSH.iblIntensity` half) + the probe-scale-aware
// fingerprint (`macIblFingerprint`, the
// `DynamicSH.fingerprint` half). The `.mat` sources
// (`prim_lit.mat` / `prim_lit_mask.mat` with the three
// parameters + the accumulation block, verbatim GLSL — the
// shader language is the same on Metal) land with the
// world-view chunk, which owns the Filament material build;
// the doc (`docs/AMBLIT-MACOS.md` §Wiring) carries the exact
// parameter-block + fragment text to pin against, and the
// trunk's `prim_lit.mat` / `prim_lit_mask.mat` at committed
// `4e0e4e8` IS the pinned material source (the macOS renderer
// uses the same compiled `.filamat` set as Android). Do NOT
// claim a material parity the shell cannot execute yet: no
// `.mat` has been compiled here (no matc, no Filament engine),
// and no live amblit leg has run.
//
// The masked sibling's fog-hook ordering is UNPINNED (the s246
// open flag, carried): in the trunk's `prim_lit_mask.mat` the
// amblit accumulation (:305) sits BEFORE the water-fog hook
// (:308), in the same slot as the projector term — so the
// amblit term rides the same ordering question as the projector
// term and adds no new one. The first Xcode build must confirm
// the fog hook reads `postLightingColor` after both.
//
// macOS parameters (translation, never an iOS copy):
// - The bind holder is per-SESSION, not per-window: one amblit
//   bind per session, shared by every world-view window of that
//   session (the same single-set shape as the projector binding
//   and the light sync). Each window's renderer pushes the bind
//   into its OWN lit + lit-masked instances.
// - One driving camera per frame (the active/focused world
//   view); the ~1/s environment cadence is the session's, not
//   a window's.
// - No settings surface: the amblit follows the region's EEP
//   sky, its cloud shadow, and its `reflection_probe_ambiance`
//   key. No new Settings pane.
// - Mouse + keyboard, no touch: nothing in amblit takes input.
//
// FIRST XCODE BUILD pins (world-view chunk, not this one):
// - Confirm the three uniform spellings against the real
//   Filament `MaterialInstance` (`setParameter("uAmblitGrey",
//   grey)`, `setParameter("uAmblitLightDir", x, y, z)`,
//   `setParameter("uAmblitWeight", weight)`) and the `.mat`
//   parameter blocks against the term text in the doc §Wiring.
// - Confirm the `postLightingColor` accumulation order: the
//   amblit term ACCUMULATES (`+=`) AFTER the projector block's
//   plain `=`, and `postLightingColor` is still assigned exactly
//   once (the projector). The masked sibling's fog-hook
//   ordering vs `postLightingColor` is the s246 open flag.
// - Confirm the IndirectLight intensity application: the world
//   view multiplies its base intensity by `macIblIntensity`
//   (the probe-scale rule, superseding the Lumiya luminance×4
//   rule) and rebuilds the reflections fingerprint with
//   `macIblFingerprint` on the same sync — the intensity and
//   the fingerprint can never disagree about the mix.
// - Confirm `Sky.reflectionProbeAmbiance` (the base `Sky` gains
//   it when the base lands it; until then the session cycle
//   feeds the asset value or nil into `syncAmblit` — NEVER a
//   Swift-side re-derivation, and never a hardcoded 1.0 in the
//   adapter; the default lives in `MacAmblit.probeScaleForAsset`,
//   one place).
// - The noon brightness calibration is re-checked on device
//   after the wiring — the `iblIntensity` rule changes, so the
//   noon look is NOT assumed from the pre-amblit pins.
//
// Must NOT be copied (pinned non-gaps, carried from cycle 57):
// - Do NOT express the amblit term as emissive (it feeds the
//   bloom-threshold path — s258 `uGlow` — and amblit is dim
//   irradiance, not emission).
// - Do NOT express it as `ambientOcclusion` (it already carries
//   the ORM occlusion and would scale the specular IBL too).
// - Do NOT send the raw probe scale to the shader: the uniforms
//   are `uAmblitGrey` / `uAmblitLightDir` / `uAmblitWeight` (the
//   precomputed 1 − s); there is no `uAmblitProbeScale` uniform.
// - Do NOT overwrite `postLightingColor`: the amblit term
//   ACCUMULATES (`+=`) after the projector block's plain `=`.
// - Do NOT pass the raised `sunAmbient` as the amblit input:
//   `amblitBind` takes `sceneAmbient` (raw by day, moon by
//   night); the cloud-shadow raise is re-applied inside the
//   resolver.

/// The per-frame amblit uniforms for the lit materials — the
/// `Materials.reamblit` parameter set, in Swift form.
/// `grey` is `uAmblitGrey` (the non-classic per-frame grey),
/// `lightDirection` is `uAmblitLightDir` (the sample's light
/// direction, unit, Z up, towards the light), `weight` is
/// `uAmblitWeight` (the precomputed mix weight 1 − s, 0 at the
/// default probe scale — the additive vanishes and the material
/// is pure probe).
struct MacAmblitMaterialParams: Equatable {
    var grey: Float
    var lightDirection: SIMD3<Float>
    var weight: Float

    /// The material defaults (the trunk's `.mat` defaults):
    /// grey 0, weight 0 — the additive vanishes. The light
    /// direction default is the `EnvironmentLight` fallback
    /// (straight down); it cannot matter while the weight is 0,
    /// because the term multiplies by the weight.
    static let defaults = MacAmblitMaterialParams(
        grey: 0,
        lightDirection: SIMD3<Float>(0, 0, -1),
        weight: 0
    )
}

/// Build the material params from the session adapter's apply —
/// the one conversion, so the call site cannot bind a grey to a
/// different weight by accident. `probeWeight` is NOT a material
/// uniform: it rides the IndirectLight intensity instead (see
/// `macIblIntensity`).
func macAmblitMaterialParams(apply: MacAmblitApply) -> MacAmblitMaterialParams {
    MacAmblitMaterialParams(
        grey: apply.grey,
        lightDirection: apply.lightDirection,
        weight: apply.amblitWeight
    )
}

/// The per-fragment normal factor, in the shader's Float
/// precision — the viewer's `ambientLighting(norm, light_dir)`
/// (`atmosphericsFuncs.glsl:137-144`): `1 - (min(|dot|, 1) *
/// 0.5)²`, in [0.75, 1.0]. The Double resolver
/// (`MacAmblit.ambientLightingFactor`) is the same formula; this
/// is the per-fragment twin the term below uses, matching the
/// trunk's in-shader computation exactly.
func macAmblitFactor(normal: SIMD3<Float>, lightDirection: SIMD3<Float>) -> Float {
    let d = min(abs(simd.dot(normal, lightDirection)), 1) * 0.5
    return 1 - d * d
}

/// The analytic amblit term for one lit fragment (design §6,
/// E-6 remainder; the trunk's `prim_lit.mat` /
/// `prim_lit_mask.mat` accumulation block, verbatim GLSL shape):
/// `grey × ambientLightingFactor(normal, lightDir) × weight ×
/// baseColor/π`. `normal` is the (already normal-mapped)
/// fragment normal, `baseColor` the linear base colour (rgb).
/// The caller adds the result into `postLightingColor` (`+=`),
/// AFTER the projector block's plain `=` — never as a
/// replacement, never into `emissive`, never into
/// `ambientOcclusion`. At the default probe scale the weight is
/// 0 and this returns zero. Unlit materials never call it.
func macAmblitTerm(
    grey: Float,
    lightDirection: SIMD3<Float>,
    weight: Float,
    normal: SIMD3<Float>,
    baseColor: SIMD3<Float>
) -> SIMD3<Float> {
    let factor = macAmblitFactor(normal: normal, lightDirection: lightDirection)
    return grey * factor * weight * (baseColor / Float.pi)
}

// MARK: - Material binding (reamblit seam)

/// The world view's side of the amblit bind: the seam
/// `Materials.reamblit` drives. The world view implements this
/// against its lit + lit-masked material instances (one call
/// covers both, as the trunk's loop over `litInstances` +
/// `litMaskedInstances` does); until the world view lands, the
/// binding is computed and verified, never executed.
/// Instances created after a bind start with the material
/// defaults (grey 0, weight 0 — the additive vanishes) until the
/// next sync's call.
protocol MacAmblitMaterialBackend: AnyObject {
    /// Push the three amblit uniforms into every lit and
    /// lit-masked material instance.
    func applyAmblit(params: MacAmblitMaterialParams)
}

/// The current amblit binding for the session's lit materials
/// — the `Materials` half of the material pass, in Swift form.
/// Per-SESSION, not per-window (the same single-set shape as
/// the projector binding and the light sync); the world view
/// drives `reamblit` on the ~1/s environment cadence from the
/// adapter's `syncAmblit` result, right after the relight step
/// (the trunk's `WorldRenderer.syncEnvironment` order).
/// Unconditional on the dynamic-sky IBL flag: amblit is the
/// analytic ambient the viewer always applies (softenLightF),
/// independent of whether a probe exists — with the IBL off and
/// s < 1 the faces keep the amblit half and lose only the probe
/// half.
final class MacLitAmblitMaterials {
    /// The params currently bound into the lit materials, or
    /// nil before the first sync. Exposed for inspection and
    /// the doc's test vectors.
    private(set) var currentParams: MacAmblitMaterialParams?

    /// True when a bind has been applied at least once.
    var isBound: Bool { currentParams != nil }

    /// Push the adapter's apply into every lit material
    /// instance — the `Materials.reamblit` mirror. The params
    /// are built here (never by the caller) so the call site
    /// cannot bind a grey to a different weight by accident.
    /// The IndirectLight intensity (`macIblIntensity`, the s²
    /// probe weight) is applied by the world view alongside
    /// this call, from the same apply — never one without the
    /// other, so the shader additive and the IBL intensity can
    /// never disagree about the mix.
    func reamblit(apply: MacAmblitApply, backend: MacAmblitMaterialBackend) {
        let params = macAmblitMaterialParams(apply: apply)
        currentParams = params
        backend.applyAmblit(params: params)
    }

    /// Clear the binding without touching the backend's
    /// instances (logout / teardown — the backend destroys its
    /// instances itself). Prefer a fresh `reamblit` on the live
    /// path so the backend keeps the term in step with the
    /// environment.
    func reset() {
        currentParams = nil
    }
}

// MARK: - IBL intensity consequence (DynamicSH.iblIntensity)

/// The Lumiya luminance×4 factor (`DynamicSH.IBL_INTENSITY_FACTOR`).
let macIblIntensityFactor: Float = 4.0
/// The base clamp floor (`DynamicSH.IBL_INTENSITY_MIN`) — the
/// base (before the probe weight) never drops below this. The
/// RESULT has no floor: at s = 0 the probe weight is 0 and the
/// intensity is 0.0 (the old 0.05 result floor is GONE — it
/// would leak probe light at s = 0).
let macIblIntensityMin: Float = 0.05
/// The intensity clamp (`DynamicSH.IBL_INTENSITY_MAX`).
let macIblIntensityMax: Float = 4.0

/// The IndirectLight intensity from the ambient and the probe
/// scale — the `DynamicSH.iblIntensity(ambient, probeScale)`
/// mirror (design §6, E-6 remainder, session 262): the Lumiya
/// luminance×4 base (mean linear luminance of the ambient,
/// `0.2126R + 0.7152G + 0.0722B`, times 4, clamped to
/// [0.05, 4.0]) times the viewer's probe weight
/// (`MacAmblit.probeMixWeights` — `s²` in the normal [0, 1]
/// range, the raw scale above 1, 0 below 0), clamped to
/// [0, 4.0]. At s = 1 this is exactly the old Lumiya rule; at
/// s = 0 the IndirectLight contributes nothing and the diffuse
/// is pure amblit (the `uAmblitWeight` additive in the lit
/// materials). `ambient` is the preset's display-space RGB (the
/// same values the environment puts into the lighting ambient);
/// `probeScale` is the sky's resolved `reflectionProbeAmbiance`
/// (1.0 by default). The noon SH coefficients themselves are
/// untouched — only the intensity rule changed, and the noon
/// brightness calibration must be re-checked on device, not
/// assumed.
func macIblIntensity(ambient: SIMD3<Float>, probeScale: Double) -> Float {
    let lum = 0.2126 * ambient.x + 0.7152 * ambient.y + 0.0722 * ambient.z
    let base = min(max(lum * macIblIntensityFactor, macIblIntensityMin), macIblIntensityMax)
    let probeWeight = Float(MacAmblit.probeMixWeights(probeScale).probeWeight)
    return min(max(base * probeWeight, 0), macIblIntensityMax)
}

// MARK: - Probe-scale-aware fingerprint (DynamicSH.fingerprint)

/// The SH-coefficient quantum (`DynamicSH.SH_FINGERPRINT_QUANTUM`).
let macShFingerprintQuantum: Float = 0.002
/// The intensity quantum (`DynamicSH.INTENSITY_FINGERPRINT_QUANTUM`).
/// An absolute 0.01 step (the trunk's deliberate deviation from
/// Lumiya's relative step, which collapsed to round(100) = 100
/// for every positive intensity and could never move the
/// fingerprint — an ambient-only change went stale).
let macIntensityFingerprintQuantum: Float = 0.01

private func macIblQuantize(_ value: Float, step: Float) -> Int64 {
    // Kotlin `Math.round(Float)` — half-up: floor(x + 0.5).
    // Swift `.rounded()` is half-away-from-zero, which differs
    // at exactly .5 on negative values; the trunk's rule is
    // floor(x + 0.5), so spell it out.
    guard step > 0 else { return 0 }
    return Int64(floor(value / step + 0.5))
}

/// The change-detection fingerprint for the app-side
/// IndirectLight rebuild — the `DynamicSH.fingerprint` mirror
/// (Lumiya's rebuild-on-apply): quantized so a rebuild happens
/// only when something visible moved. The world view feeds the
/// probe-scale-aware intensity (`macIblIntensity(ambient,
/// probeScale)`) here, so a probe-scale move changes the
/// fingerprint and rebuilds the IndirectLight and the cubemap
/// skybox on the same sync (the trunk's
/// `ReflectionsManager.update` fingerprints with the same
/// probe-scale-aware intensity — the two fingerprints agree).
/// Wrapping arithmetic (`&*` / `&+`): the trunk's Kotlin `Long`
/// arithmetic wraps on overflow; Swift traps by default, so the
/// wrapping operators are load-bearing, not style.
func macIblFingerprint(sh: [Float], intensity: Float) -> Int64 {
    var fp: Int64 = 17
    for v in sh {
        fp = fp &* 31 &+ macIblQuantize(v, step: macShFingerprintQuantum)
    }
    fp = fp &* 31 &+ macIblQuantize(intensity, step: macIntensityFingerprintQuantum)
    return fp
}

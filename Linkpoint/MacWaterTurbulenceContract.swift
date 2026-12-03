import Foundation
import simd

// MARK: - Killer Frost water prims, T turbulence consumer (cycle 96)
//
// The Filament MATERIAL-side consumer contract for the T
// turbulence key (spec §3 `T`, 0-1): what the future water
// material must do with the uniform `MacWaterPrimUniforms`
// already carries per sync (`turbulence`, cycle 96 — the
// cycle-94 seam, fed from the description's T key, parsed
// and clamped 0...1 in `MacWaterPrim.swift`). Read from the
// trunk's `water.mat` itself (blob `8f354694`, 19,686 B,
// CHANGED in `20ed5243` — the parent tree `976bd7b6`
// carries the old blob `293ad0ba`, 17,743 B), fetched via
// the GitHub API by the macOS leg itself — never briefed
// from a summary alone; refs in
// `hidden_files/c96-ref-android/` (commit JSON, all 4
// fetched blobs SHA-verified: `water.mat` `8f354694`,
// `WaterPrimRenderer.kt` `165842ea`,
// `WaterPrimRender.kt` `4baba386`,
// `WaterTurbulenceMaterialTest.kt` `a87a1325`, plus the
// parent tree JSON proving the old `water.mat` blob).
//
// There is still NO Filament entity and NO water.mat on
// macOS, and the Filament world-view wiring (O87-1) is the
// pending home — so this file records the contract the
// future Filament water material must satisfy, TRANSLATED
// to macOS parameters (never an iOS copy): the uniform
// name + type + range + default, the (1 + T) small-wave
// boost in both paths, the T = 0 identity pin, and the
// exclusions. It is pure model — no Filament, no Metal,
// no AppKit — so it compiles (when Xcode exists) and pins
// behaviour without touching any live Filament surface
// (there is none). The backend that owns the material
// instance applies this contract verbatim when the world
// view lands (O87-1); until then nothing on screen changes.
//
// Uniform (water.mat parameter block, verbatim):
// - `uTurbulence` (float) — the T turbulence, spec §3
//   range 0-1, `.mat` default 0: a prim without the key,
//   and the region water (which has no description),
//   render exactly as before. Declared last in the
//   parameter block:
//   `{ type : float,  name : uTurbulence }`.
//
// The normal-mapped path (water.mat fragment, the
// `uUseNormalMap > 0.5` branch): T boosts the small-wave
// layers (littleA/littleB, the high-frequency chop)
// RELATIVE to the big wave — a uniform scale of the field
// would be normalised away by the `normalize()` below,
// so the boost sits on the 0.4/0.6 weights:
// `vec3 wavef = (wave1 + wave2 * 0.4 * (1.0 + uTurbulence)
//   + wave3 * 0.6 * (1.0 + uTurbulence)) * 0.5;`
// At T = 0 the weights are today's 0.4/0.6 exactly; at
// T = 1 the small waves count double. The surface normal
// (`normal = normalize(wavef)`), the IBL normal
// (`normalIbl = normalize(wavef * uNormalScaleMap)` with
// `waveIbl.z *= 2.0`), and the glint (`radianceScale`
// from `normalize(wavef)`) all move with T, because they
// all derive from wavef. The per-layer fresnel uses the
// RAW layers (`wave1`, `wave2`, `wave3` — `df3`), so it
// does NOT move with T. Rejected by the trunk (see the
// `.mat` comment): scaling `uNormalScaleMap` (the `n`
// key) — that only touches the IBL reflection normal,
// duplicates `n`'s job, and never moves the surface or
// the glint; and scroll jitter on the fetch coordinates
// — chaotic phase, harder to pin at source level, risks
// aliasing.
//
// The analytic-fallback path (water.mat fragment, the
// `else` branch): the four-wave slope scales by the same
// factor, AFTER the wave loop and BEFORE the normal is
// built from it:
// `slope *= 1.0 + materialParams.uTurbulence;`
// `normal = normalize(vec3(-slope * uNormalScale, 1.0));`
// Scaling the slope changes the normal's direction
// (slope vs the fixed 1.0 z), so it survives the
// `normalize()`, unlike a uniform scale of the final
// normal. T = 0 leaves today's slope untouched. The
// fallback's phase still uses uTime only (cycle 95's
// boundary stands: W/O never enter the fallback).
//
// T = 0 identity: with T = 0 the normal-mapped path
// computes `(wave1 + wave2 * 0.4 + wave3 * 0.6) * 0.5`
// (the cycle-95 combination, verbatim) and the fallback
// computes today's slope — the surface is byte-for-byte
// today's surface in both paths. The trunk pins this in
// `WaterTurbulenceMaterialTest` 4/4
// (`turbulenceUniformDeclared`,
// `normalPathBoostsSmallWavesRelatively`,
// `analyticPathScalesSlope`,
// `turbulenceReadInExactlyThreePlaces` — the uniform is
// read exactly three times in `water.mat`: twice in the
// wavef line, once in the analytic slope).
//
// Exclusions (the uniform is read exactly three times —
// no other consumer exists in `water.mat`):
// - Region water NEVER sets it: the trunk's only
//   `setParameter("uTurbulence", ...)` in `20ed5243` is
//   the prim-water one (`WaterPrimRenderer.kt:435`); the
//   region instance (owned by `EnvironmentRenderer`,
//   untouched by this commit) stays at the `.mat`
//   default 0.
// - The underwater variant does NOT consume it:
//   `underwater.mat` (c95 blob `dabd483f`, untouched by
//   this commit) contains no `uTurbulence` and no wave
//   terms.
// - The finite-box side walls do NOT consume it: the
//   walls are `prim_blend` entities (cycle 88), not
//   instances of the water material, so they never see
//   the uniform.
//
// Per-sync feed (the existing seam, cycle 94): the
// description's T key is parsed in `MacWaterPrim.swift`
// (`case "T"`, clamped 0...1 at parse), carried as
// `turbulence: Float?` through
// `MacWaterPrimRender.swift` (`ResolvedWaterParams`,
// passthrough from `settings.turbulence`), and resolved
// per sync in `MacWaterPrimUniforms.make` as
// `turbulence: p.turbulence ?? 0` — the macOS shape of
// the trunk's `mi.setParameter("uTurbulence",
// p.turbulence ?: 0f)` (`WaterPrimRenderer.kt:435`,
// unconditional per sync). The backend applies
// `uniforms.turbulence` onto `uTurbulence` every sync
// (`MacWaterPrimRendererBackend.applyWaterPrimUniforms`);
// absent (nil) means 0 means today's surface exactly.
// No live caller feeds a real T key yet (no world view
// feeding supplies — O94.4); the contract is the spec
// the caller and the backend must both satisfy when it
// lands.
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so
// there is nothing to translate across the iOS/macOS
// parameter split; the per-sync application lives in
// `MacWaterPrimRenderer.sync`, whose uniforms feed the
// macOS Filament-on-Metal backend when the world view
// lands (O87-1).
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The Filament material-side consumer contract for prim
/// water turbulence (cycle 96, trunk `water.mat` blob
/// `8f354694`).
enum MacWaterTurbulenceContract {

    /// `uTurbulence` — float, the T turbulence (spec §3, 0-1).
    static let turbulenceParameterName = "uTurbulence"
    /// Spec §3 range for T: 0...1. The macOS parse clamps
    /// into this range (`MacWaterPrim.swift`, `case "T"`);
    /// no clamp was observed at the trunk's apply site in
    /// the fetched blobs — the range is the spec's, and
    /// the macOS clamp is macOS-side enforcement of it.
    static let turbulenceRange: ClosedRange<Float> = 0...1
    /// `.mat` default 0 — a prim without the key, and the
    /// region water, render exactly as before.
    static let turbulenceDefault: Float = 0
    /// wave2 combination weight at T = 0 (today's value).
    static let wave2Weight: Float = 0.4
    /// wave3 combination weight at T = 0 (today's value).
    static let wave3Weight: Float = 0.6
    /// Combination scale (`(...) * 0.5`).
    static let combinationScale: Float = 0.5
    /// Region water NEVER sets `uTurbulence` — it stays at
    /// the `.mat` default 0 (the trunk's only set site in
    /// `20ed5243` is the prim-water one).
    static let regionWaterSetsTurbulence = false
    /// `underwater.mat` has no wave terms and does not
    /// consume T (no `uTurbulence` in blob `dabd483f`).
    static let underwaterConsumesTurbulence = false
    /// The finite-box side walls are `prim_blend` entities,
    /// not water-material instances — they never see T.
    static let wallsConsumeTurbulence = false
    /// The per-layer fresnel uses the RAW wave layers, so
    /// it does NOT move with T (only the wavef-derived
    /// normal, IBL normal, and glint do).
    static let perLayerFresnelMovesWithTurbulence = false

    /// The (1 + T) boost factor: 1 at T = 0, 2 at T = 1.
    /// Applied to the small-wave weights in the
    /// normal-mapped path and to the analytic slope in
    /// the fallback — the same factor in both paths.
    static func boostFactor(turbulence: Float) -> Float {
        1 + turbulence
    }

    /// The small-wave weights at `turbulence`:
    /// `(0.4 * (1 + T), 0.6 * (1 + T))`. At T = 0 these
    /// are today's 0.4/0.6 exactly; at T = 1 the small
    /// waves count double.
    static func smallWaveWeights(turbulence: Float) -> (wave2: Float, wave3: Float) {
        let boost = boostFactor(turbulence: turbulence)
        return (wave2Weight * boost, wave3Weight * boost)
    }

    /// The combined wave field, per the water.mat recipe:
    /// `(wave1 + wave2 * 0.4 * (1 + T) + wave3 * 0.6 *
    /// (1 + T)) * 0.5`. Pure — the backend's material
    /// computes this; the surface normal, the IBL normal,
    /// and the glint all derive from it. At T = 0 this is
    /// the cycle-95 combination verbatim.
    static func combinedField(
        wave1: SIMD3<Float>,
        wave2: SIMD3<Float>,
        wave3: SIMD3<Float>,
        turbulence: Float
    ) -> SIMD3<Float> {
        let weights = smallWaveWeights(turbulence: turbulence)
        return (wave1 + wave2 * weights.wave2 + wave3 * weights.wave3) * combinationScale
    }

    /// The analytic-fallback slope at `turbulence`:
    /// `slope * (1 + T)`, applied after the wave loop and
    /// before the normal is built from it. At T = 0 the
    /// slope is today's slope untouched.
    static func scaledSlope(_ slope: SIMD2<Float>, turbulence: Float) -> SIMD2<Float> {
        slope * boostFactor(turbulence: turbulence)
    }

    /// The per-sync feed value for `uTurbulence`: the
    /// description's T (already clamped 0...1 at parse),
    /// defaulting to 0 when absent — the macOS shape of
    /// the trunk's `p.turbulence ?: 0f`, applied
    /// unconditionally every sync.
    static func feedValue(turbulence: Float?) -> Float {
        turbulence ?? turbulenceDefault
    }
}

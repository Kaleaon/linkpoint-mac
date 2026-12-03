import Foundation
import simd

// MARK: - Killer Frost water prims, W/O consumer (cycle 95)
//
// The Filament MATERIAL-side consumer contract for the S/W/O
// renderer keys (cycle 94): what the future water material
// must do with the uniforms `MacWaterPrimUniforms.make`
// already computes per sync (`MacWaterPrimWind.resolve` +
// `scaledTime`, cycle 94, trunk `1e424b26`). Read from the
// trunk's `water.mat` itself (blob `293ad0ba`, 17,743 B,
// UNCHANGED in `1e424b26` — the parent tree `993924d9`
// carries the same blob; the trunk commit changes no shader),
// fetched via the GitHub API by the macOS leg itself —
// never briefed from a summary alone; refs in
// `hidden_files/c95-ref-android/` (commit JSON, all 5
// fetched blobs SHA-verified: `water.mat` `293ad0ba`,
// `WaterPrimRenderer.kt` `f2664418`, `WaterPrimWind.kt`
// `53acbf22`, `WaterPrimWindTest.kt` `52510f2c`,
// `WaterPrimRender.kt` `a1b151fe`).
//
// There is still NO Filament entity and NO water.mat on
// macOS, and the Filament world-view wiring (O87-1) is the
// pending home — so this file records the contract the
// future Filament water material must satisfy, TRANSLATED
// to macOS parameters (never an iOS copy): the uniform
// names + types, the normal-map scroll computation, the
// analytic-fallback boundary, and the per-sync supply the
// existing seam already provides. It is pure model — no
// Filament, no Metal, no AppKit — so it compiles (when
// Xcode exists) and pins behaviour without touching any
// live Filament surface (there is none). The backend that
// owns the material instance applies this contract verbatim
// when the world view lands (O87-1); until then nothing on
// screen changes.
//
// Uniforms (water.mat parameter block, verbatim):
// - `uTime` (float) — the S-scaled elapsed time
//   (`MacWaterPrimWind.scaledTime`, cycle 94). S = 0
//   freezes every time-driven term; S = 2 doubles them.
// - `uWaveDir1` / `uWaveDir2` (float2) — the resolved wave
//   directions: prim-local → world via the prim yaw, then
//   rotated by the wind rotation O, then scaled by the
//   wind speed W (`MacWaterPrimWind.resolve`, cycle 94).
//   W = 2 doubles the scroll rate; O rotates the scroll
//   direction. With no keys these are the yaw-only values
//   from before — the material contract changes nothing
//   for a prim without S/W/O keys.
// - `uNormalMap` / `uNormalMap2` (sampler2d) — the EEP
//   normal map, bound white until the fetch lands; the
//   backend binds the resolved map in BOTH slots (no
//   cross-fade, `uWaterBlend` stays 0 — the cycle-87
//   normal-map gate), and flips `uUseNormalMap` to 1
//   the first sync whose cache holds it.
// - `uWaterBlend` (float) — the current/next map mix; 0
//   on macOS until a second map exists to cross-fade to.
// - `uUseNormalMap` (float) — the gate: the normal-map
//   path runs only when `uUseNormalMap > 0.5`; otherwise
//   the analytic four-wave fallback runs.
// - `uNormalScaleMap` (float3) — the normal-scale map:
//   it touches ONLY the reflection normal (the sampled
//   field is scaled by it, `waveIbl.z *= 2.0`); the main
//   surface normal is the unscaled field (waterF:230).
//   The macOS supply for it is the description's wavelet
//   normal scale (`MacWaterPrimUniforms.normalScale`);
//   the exact packing onto the float3 is the backend's
//   when the material lands (O95-2), not invented here.
//
// The scroll computation (water.mat fragment, the
// `uUseNormalMap > 0.5` branch, waterV/waterF recipe):
// `float t = uTime * 0.5 * uDynamicWaves` (cycle 105, trunk
// `e32ae6d3` — the Y dynamic-waves gate; Y = 1 reproduces
// the cycle-95 phase time `uTime * 0.5` exactly, Y = 0
// freezes the scroll at its t = 0 positions), then three
// scrolling coordinate sets per map, six fetches, each layer mixed
// current/next by `uWaterBlend`, combined
// `(wave1 + wave2 * 0.4 + wave3 * 0.6) * 0.5`:
// - bigWave:   `vWorld.xy * (0.04, 0.04) + uWaveDir1 * t * 0.055`
// - littleA:   `vWorld.xy * (0.45, 0.9)  + uWaveDir2 * t * 0.13`
// - littleB:   `vWorld.xy * (0.1, 0.2)   + uWaveDir1 * t * 0.1`
// The tangent basis is the identity (tangent +X, bitangent
// +Y, normal +Z), so the sampled field is already
// world-space; the viewer computes the coords in the
// vertex stage on an 8x8 grid while the trunk computes
// them per fragment on a single quad — the values are the
// same, only the stage differs.
//
// Analytic-fallback boundary (water.mat fragment, the
// `else` branch): the four-wave fallback reads the FIXED
// web-renderer wave tables (`uFrequency` / `uPhase` /
// `uAmplitude` float4, `uDirection01` / `uDirection23`
// float4 — `MacWaterPrimUniforms.waveFrequency` /
// `wavePhase` / `waveAmplitude` / `waveDirection01` /
// `waveDirection23`), which are NOT the description's
// wave directions. Its phase is
// `dot(direction, vWorld.xy) * frequency + uTime * phase`.
// W and O NEVER enter the fallback — they move only the
// normal-mapped path. S moves BOTH paths, through uTime
// only. A material that applied W/O to the fallback
// would contradict the trunk shader.
//
// Per-sync supply (the existing seam, cycle 94): the
// renderer resolves the wind once per sync in
// `MacWaterPrimUniforms.make` and carries `timeSeconds`
// (S-scaled) and `waveDirection1/2` (resolved) in the
// uniforms; the backend applies them onto the material
// instance unconditionally every sync (`MacWaterPrimRendererBackend.applyWaterPrimUniforms`),
// so the scroll keeps moving at the object-sync cadence.
// No live caller feeds real S/W/O keys yet (no world view
// feeding supplies — O94.4); the contract is the spec the
// caller and the backend must both satisfy when it lands.
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so there
// is nothing to translate across the iOS/macOS parameter
// split; the per-sync application lives in
// `MacWaterPrimRenderer.sync`, whose uniforms feed the
// macOS Filament-on-Metal backend when the world view
// lands (O87-1).
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The Filament material-side consumer contract for prim
/// water (cycle 95, trunk `water.mat` blob `293ad0ba`).
enum MacWaterPrimMaterialContract {

    /// `uTime` — float, the S-scaled elapsed time.
    static let timeParameterName = "uTime"
    /// `uWaveDir1` — float2, the resolved large-wave direction.
    static let waveDirection1ParameterName = "uWaveDir1"
    /// `uWaveDir2` — float2, the resolved small-wave direction.
    static let waveDirection2ParameterName = "uWaveDir2"
    /// `uNormalMap` — sampler2d, the current normal map.
    static let normalMapParameterName = "uNormalMap"
    /// `uNormalMap2` — sampler2d, the next normal map (cross-fade).
    static let normalMap2ParameterName = "uNormalMap2"
    /// `uWaterBlend` — float, the current/next map mix (0 on macOS).
    static let waterBlendParameterName = "uWaterBlend"
    /// `uUseNormalMap` — float, the normal-map path gate.
    static let useNormalMapParameterName = "uUseNormalMap"
    /// `uNormalScaleMap` — float3, scales only the reflection normal.
    static let normalScaleMapParameterName = "uNormalScaleMap"

    /// `t = uTime * 0.5` (water.mat fragment: the draw pool's
    /// phase time is elapsed * 0.5) — before the cycle-105 Y
    /// gate; the gated time is `uTime * 0.5 * uDynamicWaves`
    /// (`MacWaterDynamicWavesContract.gatedWaveTime`), and
    /// `scrollOffset` / `scrollCoordinates` below take that
    /// gate as a parameter (default 1 = today's phase time).
    static let timeFactor: Float = 0.5
    /// bigWave scroll coefficient (`uWaveDir1 * t * 0.055`).
    static let bigWaveCoefficient: Float = 0.055
    /// littleA scroll coefficient (`uWaveDir2 * t * 0.13`).
    static let littleACoefficient: Float = 0.13
    /// littleB scroll coefficient (`uWaveDir1 * t * 0.1`).
    static let littleBCoefficient: Float = 0.1
    /// bigWave world-XY base scale (`vWorld.xy * (0.04, 0.04)`).
    static let bigWaveBaseScale = SIMD2<Float>(0.04, 0.04)
    /// littleA world-XY base scale (`vWorld.xy * (0.45, 0.9)`).
    static let littleABaseScale = SIMD2<Float>(0.45, 0.9)
    /// littleB world-XY base scale (`vWorld.xy * (0.1, 0.2)`).
    static let littleBBaseScale = SIMD2<Float>(0.1, 0.2)
    /// wave2 combination weight (`wave1 + wave2 * 0.4 + wave3 * 0.6`).
    static let wave2Weight: Float = 0.4
    /// wave3 combination weight.
    static let wave3Weight: Float = 0.6
    /// Combination scale (`(...) * 0.5`).
    static let combinationScale: Float = 0.5
    /// The normal-map path runs only when `uUseNormalMap > 0.5`.
    static let normalMapGateThreshold: Float = 0.5
    /// Cross-fade stays 0 on macOS: no second map exists to
    /// cross-fade to, so the backend binds the resolved map
    /// in both slots (the cycle-87 normal-map gate).
    static let waterBlend: Float = 0
    /// The analytic fallback NEVER sees W or O — its wave
    /// directions are the fixed `uDirection01/23` tables,
    /// not the description's. A material that applied W/O
    /// to the fallback would contradict the trunk shader.
    static let analyticFallbackUsesWindKeys = false

    /// The three scrolling texture coordinates for one
    /// fragment, per the water.mat recipe.
    struct ScrollCoordinates: Equatable {
        /// `vWorld.xy * (0.04, 0.04) + uWaveDir1 * t * 0.055`.
        var bigWave: SIMD2<Float>
        /// `vWorld.xy * (0.45, 0.9) + uWaveDir2 * t * 0.13`.
        var littleA: SIMD2<Float>
        /// `vWorld.xy * (0.1, 0.2) + uWaveDir1 * t * 0.1`.
        var littleB: SIMD2<Float>
    }

    /// The scroll offset one direction contributes at
    /// `timeSeconds`: `direction * t * coefficient` with
    /// `t = timeSeconds * 0.5 * dynamicWaves`. W scales it through the
    /// direction's magnitude; O rotates it through the
    /// direction; S = 0 freezes it (`t = 0`); Y = 0 freezes
    /// it too (`t = 0` — the wave-time gate, cycle 105),
    /// while Y = 1 is today's offset exactly.
    static func scrollOffset(
        direction: SIMD2<Float>,
        timeSeconds: Float,
        coefficient: Float,
        dynamicWaves: Float = 1
    ) -> SIMD2<Float> {
        direction * (timeSeconds * timeFactor * dynamicWaves) * coefficient
    }

    /// The three scrolling texture coordinates for a
    /// fragment at `worldXY`, per the water.mat recipe.
    /// `timeSeconds` is the S-scaled time (`uTime`);
    /// `waveDirection1/2` are the resolved directions
    /// (`uWaveDir1/2`); `dynamicWaves` is the Y gate
    /// (cycle 105 — 0 freezes the scroll at its t = 0
    /// positions, 1 is today's scroll). Pure — the backend applies these
    /// coords (or the offsets, equivalently) when it
    /// samples the bound normal map.
    static func scrollCoordinates(
        worldXY: SIMD2<Float>,
        timeSeconds: Float,
        waveDirection1: SIMD2<Float>,
        waveDirection2: SIMD2<Float>,
        dynamicWaves: Float = 1
    ) -> ScrollCoordinates {
        ScrollCoordinates(
            bigWave: worldXY * bigWaveBaseScale
                + scrollOffset(direction: waveDirection1, timeSeconds: timeSeconds, coefficient: bigWaveCoefficient, dynamicWaves: dynamicWaves),
            littleA: worldXY * littleABaseScale
                + scrollOffset(direction: waveDirection2, timeSeconds: timeSeconds, coefficient: littleACoefficient, dynamicWaves: dynamicWaves),
            littleB: worldXY * littleBBaseScale
                + scrollOffset(direction: waveDirection1, timeSeconds: timeSeconds, coefficient: littleBCoefficient, dynamicWaves: dynamicWaves))
    }
}

import Foundation
import simd

// MARK: - Killer Frost water prims, Y dynamic-waves gate (cycle 105)
//
// The Filament MATERIAL-side consumer contract for the Y
// dynamic-waves key (spec §3 `Y`, 0/1): what the future water
// material must do with the uniform `MacWaterPrimUniforms`
// already carries per sync (`dynamicWaves`, cycle 105 — the
// cycle-94 seam, fed from the description's Y key, parsed as
// 0/1 in `MacWaterPrim.swift`). Read from the trunk's
// `water.mat` itself (blob `781e1434`, 21,397 B, CHANGED in
// `e32ae6d3` — the parent tree `7984769a`'s parent
// `3b0b7c70` carries the old blob `8f354694`, 19,686 B, the
// cycle-96 blob), fetched via the GitHub API by the macOS
// leg itself — never briefed from a summary alone; refs in
// `hidden_files/c105-ref-android/` (commit JSON, all 6
// fetched blobs SHA-verified: `water.mat` `781e1434`,
// `EnvironmentRenderer.kt` `cff4f24a`,
// `WaterPrimRenderer.kt` `275644ab`,
// `WaterPrimRender.kt` `34a5df4e`,
// `WaterDynamicWavesMaterialTest.kt` `7ef32320`,
// `WaterNormalMapTest.kt` `d717c4a3`, plus the parent
// `water.mat` blob `8f354694` proving the old lines).
//
// There is still NO Filament entity and NO water.mat on
// macOS, and the Filament world-view wiring (O87-1) is the
// pending home — so this file records the contract the
// future Filament water material must satisfy, TRANSLATED
// to macOS parameters (never an iOS copy): the uniform
// name + type + default, the wave-time gate in both paths,
// the wake exclusion, and the region-water pin. It is pure
// model — no Filament, no Metal, no AppKit — so it compiles
// (when Xcode exists) and pins behaviour without touching
// any live Filament surface (there is none). The backend
// that owns the material instance applies this contract
// verbatim when the world view lands (O87-1); until then
// nothing on screen changes.
//
// Uniform (water.mat parameter block, verbatim — declared
// after `uTurbulence`, last in the block):
// - `uDynamicWaves` (float) — the Y dynamic waves, spec §3
//   0/1, `.mat` default 1: a prim without the key, and the
//   region water (which has no description), render exactly
//   as before, animated. Declared:
//   `{ type : float,  name : uDynamicWaves, default : 1.0 }`.
//
// The normal-mapped path (water.mat fragment, the
// `uUseNormalMap > 0.5` branch): Y gates the wave time
// itself, so the scroll freezes with the phase:
// `float t = materialParams.uTime * 0.5 *
//   materialParams.uDynamicWaves;`
// At Y = 0 the three scrolling coordinate sets stop moving
// (`bigWave` / `littleA` / `littleB` hold their t = 0
// positions) while the spatial terms still vary across the
// surface — the surface holds a static snapshot of the wave
// pattern, only the phase stops. At Y = 1 the line is the
// cycle-95 phase time exactly (`uTime * 0.5`), so today's
// animated surface is reproduced. The old un-gated line
// (`float t = materialParams.uTime * 0.5;`) is GONE from
// the trunk shader — a material that kept it would animate
// against a frozen Y = 0.
//
// The analytic-fallback path (water.mat fragment, the
// `else` branch): Y gates the phase term of each of the
// four waves, so the slope loop freezes at its t = 0 shape:
// `float arg = dot(direction[i], vWorld.xy) * frequency[i]
//   + materialParams.uTime * materialParams.uDynamicWaves
//   * phase[i];`
// At Y = 0 every `arg` is its t = 0 value, so the slope —
// and the normal built from it — is the frozen field. At
// Y = 1 the line is the cycle-97 phase exactly. The old
// un-gated line is GONE here too. The (1 + T) slope factor
// (cycle 96) still applies after the loop, unchanged: T
// and Y compose, they never fight — T scales the frozen
// slope's magnitude, Y stops its phase.
//
// The displacer wake is NOT gated: its call sites still
// pass raw `uTime` (`materialParams.uTime, wakeSlope`),
// never the gated value, so a wake keeps rippling against
// a frozen surface. S still scales `uTime` itself
// (`MacWaterPrimWind.scaledTime`, cycle 94), so S = 0
// freezes EVERYTHING including the wake, while Y = 0
// freezes only the waves. Rejected by the trunk (see the
// `.mat` comment): dropping the waves entirely at Y = 0
// (a flat normal) — the key reads as a motion toggle, and
// a frozen pattern still reads as water; and gating the
// glint/fresnel — they derive from the same normal, so
// they freeze with it for free.
//
// Y = 1 identity: with Y = 1 (or absent — the feed below
// defaults nil to 1) the normal-mapped path computes the
// cycle-95 scroll verbatim and the fallback computes the
// cycle-97 phase verbatim — the surface is byte-for-byte
// today's surface in both paths. The trunk pins this in
// `WaterDynamicWavesMaterialTest` 5/5
// (`dynamicWavesUniformDeclared`,
// `regionWaterSetsDynamicWavesOne`, `normalPathGatesWaveTime`,
// `analyticPathGatesPhase`,
// `dynamicWavesReadInExactlyTwoPlacesAndWakeNotGated` — the
// uniform is read exactly twice in `water.mat`: once in the
// wave-time line, once in the analytic phase).
//
// Exclusions (the uniform is read exactly twice — no other
// consumer exists in `water.mat`):
// - Region water sets it EXPLICITLY to 1 at creation:
//   the trunk's `EnvironmentRenderer` sets
//   `waterMi.setParameter("uDynamicWaves", 1f)` because the
//   region water has no description, so it is always
//   animated — the same value the `.mat` declares as its
//   default. (The `.mat` default cannot be confirmed from
//   matc's reflection output, so the region instance sets
//   it explicitly rather than relying on it; the prim
//   water sets it per sync in `MacWaterPrimRenderer`.)
//   On macOS the region-water material instance is owned
//   by the future world-view backend (`MacEnvironmentRenderer`
//   is the region-water file beside it), so the backend
//   applies `regionWaterDynamicWaves` (= 1) when it creates
//   the region instance — the same resulting instance
//   state as the trunk's creation-time set.
// - The underwater variant does NOT consume it:
//   `underwater.mat` has no wave terms and no
//   `uDynamicWaves` (the trunk's `WaterPrimRenderer`
//   comment says so verbatim).
// - The finite-box side walls do NOT consume it: the
//   walls are `prim_blend` entities (cycle 88), not
//   instances of the water material, so they never see
//   the uniform.
//
// Per-sync feed (the existing seam, cycle 94): the
// description's Y key is parsed in `MacWaterPrim.swift`
// (`case "Y"`, 0/1 at parse), carried as
// `dynamicWaves: Bool?` through
// `MacWaterPrimRender.swift` (`ResolvedWaterParams`,
// passthrough from `settings.dynamicWaves`, cycle 85),
// and resolved per sync in `MacWaterPrimUniforms.make` as
// `p.dynamicWaves == false ? 0 : 1` — the macOS shape of
// the trunk's `mi.setParameter("uDynamicWaves",
// if (p.dynamicWaves == false) 0f else 1f)`
// (`WaterPrimRenderer.kt:438`, unconditional per sync).
// The backend applies `uniforms.dynamicWaves` onto
// `uDynamicWaves` every sync
// (`MacWaterPrimRendererBackend.applyWaterPrimUniforms`);
// absent (nil) means 1 means today's animated surface.
// No live caller feeds a real Y key yet (no world view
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
/// water dynamic waves (cycle 105, trunk `water.mat` blob
/// `781e1434`).
enum MacWaterDynamicWavesContract {

    /// `uDynamicWaves` — float, the Y dynamic waves (spec §3, 0/1).
    static let dynamicWavesParameterName = "uDynamicWaves"
    /// `.mat` default 1 — a prim without the key, and the
    /// region water, render exactly as before, animated.
    static let dynamicWavesDefault: Float = 1
    /// The region water instance sets `uDynamicWaves` to 1
    /// EXPLICITLY at creation (the trunk's
    /// `EnvironmentRenderer` set) — the region water has no
    /// description, so it is always animated. The `.mat`
    /// default is 1 as well, but the region instance does
    /// not rely on it (matc's reflection does not expose
    /// `.mat` parameter defaults).
    static let regionWaterDynamicWaves: Float = 1
    /// The region water DOES set `uDynamicWaves` (unlike
    /// `uTurbulence`, which it never sets — cycle 96).
    static let regionWaterSetsDynamicWaves = true
    /// `underwater.mat` has no wave terms and does not
    /// consume Y (no `uDynamicWaves` in it).
    static let underwaterConsumesDynamicWaves = false
    /// The finite-box side walls are `prim_blend` entities,
    /// not water-material instances — they never see Y.
    static let wallsConsumeDynamicWaves = false
    /// The normal-mapped wave-time factor (`uTime * 0.5`,
    /// the cycle-95 phase time) — Y multiplies it, so Y = 1
    /// reproduces the viewer's phase time exactly.
    static let waveTimeFactor: Float = 0.5
    /// The displacer wake is NOT gated: its call sites pass
    /// raw `uTime`, so a wake keeps rippling against a
    /// frozen surface. S = 0 still freezes the wake too,
    /// because S scales `uTime` itself.
    static let wakeGatedByDynamicWaves = false

    /// The gated wave time for the normal-mapped path:
    /// `t = uTime * 0.5 * uDynamicWaves`. At Y = 0 the
    /// scroll holds its t = 0 positions; at Y = 1 this is
    /// the cycle-95 phase time exactly.
    static func gatedWaveTime(timeSeconds: Float, dynamicWaves: Float) -> Float {
        timeSeconds * waveTimeFactor * dynamicWaves
    }

    /// The gated phase contribution for one analytic wave:
    /// `uTime * uDynamicWaves * phase`. At Y = 0 the phase
    /// term vanishes, so the wave holds its t = 0 shape;
    /// at Y = 1 this is the cycle-97 phase exactly.
    static func gatedPhase(timeSeconds: Float, phase: Float, dynamicWaves: Float) -> Float {
        timeSeconds * dynamicWaves * phase
    }

    /// The per-sync feed value for `uDynamicWaves`: the
    /// description's Y (already parsed 0/1), defaulting to
    /// 1 when absent — the macOS shape of the trunk's
    /// `if (p.dynamicWaves == false) 0f else 1f`, applied
    /// unconditionally every sync.
    static func feedValue(dynamicWaves: Bool?) -> Float {
        dynamicWaves == false ? 0 : dynamicWavesDefault
    }
}

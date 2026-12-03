import Foundation
import simd

// MARK: - Killer Frost water prims, V volumetric lighting (cycle 111)
//
// The Filament MATERIAL-side consumer contract for the V
// volumetric-lighting key (spec §3 `V`, 0/1): what the
// future underwater material must do with the uniforms
// the prim renderer sets per sync (`uLightDir` +
// `uVolumetric`, cycle 111 — the description's V key,
// parsed 0/1 in `MacWaterPrim.swift`, carried as
// `volumetricLighting: Bool?` through
// `MacWaterPrimRender.swift` (`ResolvedWaterParams`,
// passthrough from `settings.volumetricLighting`,
// cycle 85)). Read from the trunk's `underwater.mat`
// itself (blob `b04a2dce`, 6,247 B, CHANGED in
// `09a2beda` — the parent `7d63ca88` carries the old blob
// `dabd483f`, 4,380 B, which has no `uVolumetric`),
// fetched via the GitHub API by the macOS leg itself —
// never briefed from a summary alone; refs in
// `hidden_files/c111-ref-android/` (commit JSON,
// `underwater.mat` blob `b04a2dce` (6,247 B),
// `WaterPrimRender.kt` blob `1a7fa384` (26,045 B),
// `WaterPrimRenderer.kt` blob `6bf64893` (29,013 B),
// `WaterUnderwaterMaterialTest.kt` blob `d3a15785`
// (4,745 B), `WaterVolumetricMaterialTest.kt` blob
// `076d04f8` (5,995 B) — all five blob SHAs recomputed
// and matching the API-reported file list; the binary
// `underwater.filamat` blob `74fd4929` was NOT fetched —
// disk sits below the 55 GB floor, and macOS holds no
// `.filamat` anyway).
//
// There is still NO Filament entity and NO underwater.mat
// on macOS, and the Filament world-view wiring (O87-1) is
// the pending home — so this file records the contract
// the future Filament underwater material must satisfy,
// TRANSLATED to macOS parameters (never an iOS copy):
// the uniform names + types + defaults, the volumetric
// formula, the one application site, and the exclusions.
// It is pure model — no Filament, no Metal, no AppKit —
// so it compiles (when Xcode exists) and pins behaviour
// without touching any live Filament surface (there is
// none). The backend that owns the material instance
// applies this contract verbatim when the world view
// lands (O87-1); until then nothing on screen changes.
//
// Uniforms (underwater.mat parameter block, verbatim —
// declared after `uLightColor`, last in the block):
// - `uLightDir` (float3) — the sun direction, set by the
//   prim renderer every sync beside `uVolumetric`
//   (trunk `WaterPrimRenderer.kt:502`, from
//   `st.lightDirection`). No `.mat` default: the region
//   water never sets it and its value is unset — safe,
//   because the term below only ever runs behind the
//   `uVolumetric > 0.5` gate, and the region water's
//   `uVolumetric` stays at its default 0.
//   Declared: `{ type : float3, name : uLightDir }`.
// - `uVolumetric` (float) — the V volumetric lighting,
//   spec §3 0/1, `.mat` default 0: a prim without the
//   key, and the region water (which has no
//   description), render exactly as before. Declared:
//   `{ type : float,  name : uVolumetric, default : 0.0 }`.
//
// The trunk choice (underwater.mat fragment comment,
// verbatim in spirit): the spec gives the key but NO
// formula, and a true light-shaft pass (a screen-space
// ray march through the volume) is out of scope for this
// chunk. This surface form brightens the underwater fog
// where the eye looks toward the sun:
// `volumetric = max(dot(view, lightDir), 0)^2`, so
// looking straight at the sun doubles the fog
// contribution at V = 1 and looking away leaves it
// untouched; V = 0 is today's fog exactly. Only the fog
// term is modulated — the refracted surface tint
// (`color * fogD`) is not. The term is gated on
// `uVolumetric`: the region water never sets the uniform
// (its `.mat` default is 0) and its `uLightDir` stays
// unset, so the normalize below only ever runs when the
// prim renderer has set a real sun direction beside
// `uVolumetric = 1`. `water.mat` (the surface) and the
// finite-box walls have no fog term of their own and do
// not consume V.
//
// The exact trunk lines (underwater.mat fragment, after
// the fog terms are computed — `fogL` / `fogD` /
// `fogLinear` — and nowhere else):
// `float volumetric = 0.0;`
// `if (materialParams.uVolumetric > 0.5) {`
// `    volumetric = pow(max(dot(view, normalize(materialParams.uLightDir)), 0.0), 2.0);`
// `}`
// `color = color * fogD + fogLinear * fogL * (1.0 + materialParams.uVolumetric * volumetric);`
// `view` here is the eye-to-fragment ray (`-viewDir`,
// `viewDir` the normalised fragment→camera direction —
// the same `view` the macOS per-fragment reference in
// `WaterUnderwater.swift` already computes), and
// `lightDir` is the sun direction (toward the sun).
// Looking straight at the sun the dot is 1, squared
// still 1; at 90° and beyond the dot is 0 or negative
// and the max clamps it to 0, squared still 0 — a soft
// falloff between. The two lines are the ONLY reads of
// `uVolumetric` in underwater.mat — the gate and the
// modulation — verified by the trunk's
// `WaterVolumetricMaterialTest` 5/5
// (`volumetricUniformDeclared`,
// `volumetricTermFromSunDirection`,
// `fogModulatedByVolumetric`,
// `volumetricReadInExactlyTwoPlaces`,
// `primRendererSetsVolumetricFromResolvedParams`).
//
// V = 0 identity: with V = 0 (or absent — the feed below
// defaults nil to 0) the scale is `1.0 + 0 * volumetric`
// = 1.0 for every view direction, so the fog is
// byte-for-byte today's fog. V = 1 looking straight at
// the sun doubles the fog contribution (`1.0 + 1 * 1`);
// V = 1 looking away leaves it untouched (`1.0 + 1 * 0`).
// The refracted tint is never touched: `color * fogD`
// stands outside the modulation in the trunk line, and
// the macOS reference in `WaterUnderwater.swift`
// (`macWaterUnderwaterColor`) applies the same split.
//
// Exclusions (the uniform is read exactly twice — gate +
// modulation — no other consumer exists in
// `underwater.mat`):
// - Region water NEVER sets either uniform: the trunk's
//   `WaterPrimRenderer` comment says so verbatim ("The
//   region water never sets either and stays at the
//   .mat defaults"), and `09a2beda` touches no
//   `EnvironmentRenderer` file — unlike Y (cycle 105),
//   there is NO region-water creation-time pin for V.
//   On macOS there is likewise no region-water rule for
//   V: the region builder (`macWaterUnderwaterParams`)
//   passes volumetric 0 and the live light direction
//   (harmless — the gate never runs at 0), and the
//   region instance stays at the `.mat` default 0.
// - The surface water.mat does NOT consume V: it has no
//   fog term of its own (the trunk's `WaterPrimRenderer`
//   comment says so verbatim), so there is nothing for
//   the brightening to brighten. The surface per-sync
//   uniforms (`MacWaterPrimUniforms`) carry no V field.
// - The finite-box side walls do NOT consume V: the
//   walls are `prim_blend` entities (cycle 88), not
//   instances of the underwater material, so they never
//   see the uniform; their own fog is the prim's wall
//   fog (`MacWaterPrimWallFog`), unmodulated.
//
// Per-sync feed (the existing seam, cycle 92): the
// description's V key is parsed in `MacWaterPrim.swift`
// (`case "V"`, 0/1 at parse), carried as
// `volumetricLighting: Bool?` through
// `MacWaterPrimRender.swift` (`ResolvedWaterParams`,
// passthrough from `settings.volumetricLighting`,
// cycle 85), and resolved per sync in
// `macWaterPrimUnderwaterParams` as
// `feedValue(p.volumetricLighting)` — the macOS shape
// of the trunk's
// `uwMi.setParameter("uVolumetric", if
// (p.volumetricLighting == true) 1f else 0f)`
// (`WaterPrimRenderer.kt:503`, unconditional per sync,
// beside the `uLightDir` set from `st.lightDirection`).
// The backend applies both onto the prim's underwater
// instance every sync
// (`MacWaterPrimRendererBackend.applyWaterPrimUnderwater`);
// absent (nil) means 0 means today's fog exactly. No
// live caller feeds a real V key yet (no world view
// feeding supplies — O94.4); the contract is the spec
// the caller and the backend must both satisfy when it
// lands.
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so
// there is nothing to translate across the iOS/macOS
// parameter split; the per-sync application lives in
// `MacWaterPrimRenderer.syncUnderwater`, whose params
// feed the macOS Filament-on-Metal backend when the
// world view lands (O87-1). The region-water half is
// per-SESSION, not per-window (one underwater
// parameter set per session, shared by every world-view
// window — the `WaterUnderwater.swift` shape); the
// prim half is per-prim, one set per marked prim.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The Filament material-side consumer contract for prim
/// water volumetric lighting (cycle 111, trunk
/// `underwater.mat` blob `b04a2dce`).
enum MacWaterVolumetricContract {

    /// `uVolumetric` — float, the V volumetric lighting
    /// (spec §3, 0/1).
    static let volumetricParameterName = "uVolumetric"
    /// `uLightDir` — float3, the sun direction (toward
    /// the sun), set beside `uVolumetric` every sync.
    static let lightDirParameterName = "uLightDir"
    /// `.mat` default 0 — a prim without the key, and the
    /// region water, render exactly as before.
    static let volumetricDefault: Float = 0
    /// The V range (spec §3): 0/1, parsed as Bool in
    /// `MacWaterPrim.swift`.
    static let volumetricRange: ClosedRange<Float> = 0...1
    /// The gate threshold in the trunk line:
    /// `uVolumetric > 0.5` — the term only ever runs
    /// when the renderer set a real sun direction beside
    /// `uVolumetric = 1`; a 0/1 feed never sits near it.
    static let gateThreshold: Float = 0.5
    /// The region water NEVER sets `uVolumetric` — unlike
    /// Y (cycle 105) there is no creation-time pin; the
    /// region instance stays at the `.mat` default 0.
    static let regionWaterSetsVolumetric = false
    /// The region water NEVER sets `uLightDir` either —
    /// its value stays unset, which is safe only because
    /// the gate never runs at `uVolumetric` 0.
    static let regionWaterSetsLightDir = false
    /// `water.mat` (the surface) has no fog term of its
    /// own and does not consume V.
    static let surfaceConsumesVolumetric = false
    /// The finite-box side walls are `prim_blend`
    /// entities, not underwater-material instances — they
    /// never see V.
    static let wallsConsumeVolumetric = false
    /// The underwater variant IS the consumer — this
    /// contract is its material side.
    static let underwaterConsumesVolumetric = true

    /// The volumetric term for an eye-to-fragment ray and
    /// a sun direction: `pow(max(dot(view, normalize
    /// (lightDir)), 0), 2)`. Straight at the sun gives 1;
    /// 90° and beyond gives 0; the square is the soft
    /// falloff. Call only behind the `> 0.5` gate (see
    /// `modulatedFog`): `lightDir` must be a real sun
    /// direction, never `.zero` — normalizing zero is
    /// undefined, which is exactly why the trunk gates
    /// the term.
    static func volumetricTerm(view: SIMD3<Float>, lightDir: SIMD3<Float>) -> Float {
        let sun = simd_normalize(lightDir)
        let facing = max(simd_dot(view, sun), 0)
        return facing * facing
    }

    /// The fog scale for a V value and a volumetric term:
    /// `1 + V * volumetric`. V = 0 is 1.0 for every term;
    /// V = 1 at term 1 is 2.0.
    static func fogScale(volumetric: Float, term: Float) -> Float {
        1 + volumetric * term
    }

    /// The modulated fog contribution: the trunk's
    /// `fogLinear * fogL * (1.0 + uVolumetric *
    /// volumetric)` applied to one channel (the same
    /// factor scales all three channels). The gate is
    /// applied here, exactly as in the trunk: at V ≤ 0.5
    /// the fog is returned untouched and the term is
    /// never computed (so an unset `uLightDir` is never
    /// normalized). Only the fog term is ever passed
    /// here — the refracted tint (`color * fogD`) is not
    /// modulated.
    static func modulatedFog(_ fog: Float, volumetric: Float, view: SIMD3<Float>, lightDir: SIMD3<Float>) -> Float {
        guard volumetric > gateThreshold else { return fog }
        return fog * fogScale(volumetric: volumetric, term: volumetricTerm(view: view, lightDir: lightDir))
    }

    /// The per-sync feed value for `uVolumetric`: the
    /// description's V (already 0/1 at parse), 1 when
    /// set, 0 when absent — the macOS shape of the
    /// trunk's `if (p.volumetricLighting == true) 1f
    /// else 0f`, applied unconditionally every sync
    /// beside the `uLightDir` set.
    static func feedValue(volumetricLighting: Bool?) -> Float {
        volumetricLighting == true ? 1 : volumetricDefault
    }
}

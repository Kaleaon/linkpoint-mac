import Foundation
import simd

// MARK: - Killer Frost water prims, C caustics shimmer (cycle 109)
//
// The Filament MATERIAL-side consumer contract for the C
// caustics key (spec §3 `C`, 0-10): what the future water
// material must do with the uniform `MacWaterPrimUniforms`
// already carries per sync (`caustics`, cycle 109 — the
// cycle-94 seam, fed from the description's C key, parsed
// 0-10 in `MacWaterPrim.swift`). Read from the trunk's
// `water.mat` itself (blob `d7b21dda`, 22,874 B, CHANGED in
// `73c9bdb6` — the parent `41e8d244` carries the old blob,
// which has no `uCaustics`), fetched via the GitHub API by
// the macOS leg itself — never briefed from a summary alone;
// refs in `hidden_files/c109-ref-android/` (commit JSON,
// `water.mat` blob `d7b21dda` (22,874 B),
// `WaterPrimRender.kt` blob `af308e54` (25,900 B),
// `WaterPrimRenderer.kt` blob `0facc9bd` (27,970 B),
// `WaterCausticsMaterialTest.kt` blob `351a11e0`
// (5,307 B) — all four blob SHAs recomputed and matching
// the API-reported file list; the binary
// `water.filamat` blob `1583d8d8` was NOT fetched — disk
// sits below the 55 GB floor, and macOS holds no
// `.filamat` anyway).
//
// There is still NO Filament entity and NO water.mat on
// macOS, and the Filament world-view wiring (O87-1) is the
// pending home — so this file records the contract the
// future Filament water material must satisfy, TRANSLATED
// to macOS parameters (never an iOS copy): the uniform
// name + type + default, the surface-caustic formula, the
// one application site, and the exclusions. It is pure
// model — no Filament, no Metal, no AppKit — so it compiles
// (when Xcode exists) and pins behaviour without touching
// any live Filament surface (there is none). The backend
// that owns the material instance applies this contract
// verbatim when the world view lands (O87-1); until then
// nothing on screen changes.
//
// Uniform (water.mat parameter block, verbatim — declared
// after `uDynamicWaves`, last in the block):
// - `uCaustics` (float) — the C caustics, spec §3 0-10,
//   `.mat` default 0: a prim without the key, and the
//   region water (which has no description), render exactly
//   as before. Declared:
//   `{ type : float,  name : uCaustics, default : 0.0 }`.
//
// The trunk choice (water.mat fragment comment, verbatim
// in spirit): the spec gives the key and range but NO
// formula, and the floor-projection form (light focused
// onto the floor below the surface) needs a
// light-projection pass the trunk does not have. This
// surface form brightens the refracted colour where the
// wave field tilts the surface normal:
// `caustic = ((1 - normal.z) * 4)^2`, so flat water
// (normal.z = 1) is untouched and the tilted facets
// shimmer as the waves move. The strength scales with
// C/10, so C = 0 is today's colour exactly and C = 10
// doubles the refracted colour at full tilt. The wake
// tilt moves it too (the normal is post-wake); only the
// refracted colour is modulated — the sky reflection and
// the glint are not. Underwater.mat and the finite-box
// walls have no wave terms and do not consume C.
//
// The exact trunk lines (water.mat fragment, after the
// refracted colour is computed, after BOTH wave paths,
// from the final post-wake normal):
// `float caustic = pow(clamp((1.0 - normal.z) * 4.0, 0.0, 1.0), 2.0);`
// `refracted *= 1.0 + materialParams.uCaustics * 0.1 * caustic;`
// Note the clamp the brief's shorthand omits: the tilt
// term is clamped to [0, 1] BEFORE squaring, so the
// caustic term saturates at 1 once the normal tilts past
// normal.z = 0.75 — a normal tilted further (normal.z
// 0.5, 0, or negative) still gives caustic 1, never more.
// At normal.z = 0.9 the term is 0.4, squared to 0.16; at
// 0.95 it is 0.2, squared to 0.04. The two lines are the
// ONLY reads of `uCaustics` in water.mat — one
// application site, verified by the trunk's
// `WaterCausticsMaterialTest` 5/5
// (`causticsUniformDeclared`,
// `causticTermFromSurfaceNormal`,
// `refractedModulatedByCaustics`,
// `causticsReadInExactlyOnePlace`,
// `primRendererSetsCausticsFromResolvedParams`).
//
// C = 0 identity: with C = 0 (or absent — the feed below
// defaults nil to 0) the scale is `1.0 + 0 * caustic` =
// 1.0 for every normal, so the refracted colour is
// byte-for-byte today's colour in both wave paths. C = 10
// at full tilt (caustic 1) doubles the refracted colour.
// The normal-mapped path and the analytic-fallback path
// share the ONE site: both paths produce a single final
// surface normal (post-wake), and the caustic term is
// computed from that normal after the branch — there is
// no per-path caustic, and no second site to drift.
//
// Exclusions (the uniform is read exactly once — no other
// consumer exists in `water.mat`):
// - Region water NEVER sets it: the trunk's
//   `WaterPrimRenderer` comment says so verbatim ("the
//   region water never sets it and stays at the .mat
//   default 0"), and `73c9bdb6` touches no
//   `EnvironmentRenderer` file — unlike Y (cycle 105),
//   there is NO region-water creation-time pin for C.
//   On macOS there is likewise no region-water rule for
//   C: the region instance simply never receives the
//   uniform, and the `.mat` default 0 holds.
// - The underwater variant does NOT consume it:
//   `underwater.mat` has no wave terms and no
//   `uCaustics` (the trunk's `WaterPrimRenderer`
//   comment says so verbatim).
// - The finite-box side walls do NOT consume it: the
//   walls are `prim_blend` entities (cycle 88), not
//   instances of the water material, so they never see
//   the uniform.
//
// Per-sync feed (the existing seam, cycle 94): the
// description's C key is parsed in `MacWaterPrim.swift`
// (`case "C"`, clamped 0-10 at parse), carried as
// `caustics: Float?` through
// `MacWaterPrimRender.swift` (`ResolvedWaterParams`,
// passthrough from `settings.caustics`, cycle 85),
// and resolved per sync in `MacWaterPrimUniforms.make` as
// `p.caustics ?? 0` — the macOS shape of the trunk's
// `mi.setParameter("uCaustics", p.caustics ?: 0f)`
// (`WaterPrimRenderer.kt:447`, unconditional per sync).
// The backend applies `uniforms.caustics` onto
// `uCaustics` every sync
// (`MacWaterPrimRendererBackend.applyWaterPrimUniforms`);
// absent (nil) means 0 means today's colour exactly.
// No live caller feeds a real C key yet (no world view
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
/// water caustics (cycle 109, trunk `water.mat` blob
/// `d7b21dda`).
enum MacWaterCausticsContract {

    /// `uCaustics` — float, the C caustics (spec §3, 0-10).
    static let causticsParameterName = "uCaustics"
    /// `.mat` default 0 — a prim without the key, and the
    /// region water, render exactly as before.
    static let causticsDefault: Float = 0
    /// The C range (spec §3): 0-10, clamped at parse in
    /// `MacWaterPrim.swift`.
    static let causticsRange: ClosedRange<Float> = 0...10
    /// The region water NEVER sets `uCaustics` — unlike Y
    /// (cycle 105) there is no creation-time pin; the
    /// region instance stays at the `.mat` default 0.
    static let regionWaterSetsCaustics = false
    /// `underwater.mat` has no wave terms and does not
    /// consume C (no `uCaustics` in it).
    static let underwaterConsumesCaustics = false
    /// The finite-box side walls are `prim_blend` entities,
    /// not water-material instances — they never see C.
    static let wallsConsumeCaustics = false
    /// The tilt multiplier in the caustic term:
    /// `(1 - normal.z) * 4` — flat water (normal.z = 1)
    /// gives 0, normal.z = 0.75 saturates the clamp at 1.
    static let tiltMultiplier: Float = 4
    /// The strength scale: C/10 — C = 10 doubles the
    /// refracted colour at full tilt.
    static let strengthDivisor: Float = 10

    /// The caustic term for a final (post-wake) surface
    /// normal's z component: `pow(clamp((1 - normal.z) *
    /// 4, 0, 1), 2)`. Flat water gives 0; any normal tilted
    /// past normal.z = 0.75 saturates at 1. The trunk line
    /// verbatim, transliterated.
    static func causticTerm(normalZ: Float) -> Float {
        let tilted = min(max((1 - normalZ) * tiltMultiplier, 0), 1)
        return tilted * tilted
    }

    /// The refracted-colour scale for a caustics strength
    /// and a caustic term: `1 + C/10 * caustic`. C = 0 is
    /// 1.0 for every caustic; C = 10 at caustic 1 is 2.0.
    static func refractedScale(caustics: Float, caustic: Float) -> Float {
        1 + caustics / strengthDivisor * caustic
    }

    /// The modulated refracted colour: the trunk's
    /// `refracted *= 1.0 + uCaustics * 0.1 * caustic`
    /// applied to one channel (the same factor scales all
    /// three channels). Only the refracted colour is ever
    /// passed here — the sky reflection and the glint are
    /// not modulated.
    static func modulatedRefracted(_ refracted: Float, caustics: Float, normalZ: Float) -> Float {
        refracted * refractedScale(caustics: caustics, caustic: causticTerm(normalZ: normalZ))
    }

    /// The per-sync feed value for `uCaustics`: the
    /// description's C (already clamped 0-10 at parse),
    /// defaulting to 0 when absent — the macOS shape of
    /// the trunk's `p.caustics ?: 0f`, applied
    /// unconditionally every sync.
    static func feedValue(caustics: Float?) -> Float {
        caustics ?? causticsDefault
    }
}

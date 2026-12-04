import Foundation

// MARK: - Killer Frost water prims, R/D/P refraction resolution (cycle 112)
//
// The pure :core refraction resolution for prim water, in
// Swift: the macOS mirror of the trunk's
// `WaterPrimRefraction` (landed remote main `d7fb4747`,
// "feat(water): R/D/P refraction resolution — :core
// contract for the screen-sample pass", parent
// `09a2beda`, tree `da2c1c12`, committed
// 2026-12-03T20:41:11Z = 14:41:11 CST; 3 files +210/−2:
// new `WaterPrimRefraction.kt` +99, `WaterPrimRender.kt`
// +4/−2, new `WaterPrimRefractionTest.kt` +107), read in
// full from the GitHub API by the macOS leg itself —
// never briefed from a summary alone; refs in
// `hidden_files/c112-ref-android/` (commit JSON,
// `WaterPrimRefraction.kt` blob `a255a7eb` (4,769 B),
// `WaterPrimRender.kt` blob `90851560` (26,174 B),
// `WaterPrimRefractionTest.kt` blob `88f27b1e`
// (4,056 B) — all three blob SHAs recomputed and
// matching the API-reported file list; the parent blob
// proving the old KDoc lines is the cycle-111 blob
// already in `c111-ref-android/`
// (`WaterPrimRender.kt` `1a7fa384`, 26,045 B — copied
// to `c112-ref-android/` as `parent-WaterPrimRender.kt`
// and SHA-verified there)).
//
// Scope, proven by the trunk's own commit message (grep,
// not assumption): the screen sample NOW exists —
// `11b5e5d2`, "feat(water): screen-space refraction —
// water.mat samples the RefractionPass texture (R/D/P)",
// parent `9ec76b87`, tree `1d34a3b9`, committed
// 2026-12-04T00:52:51Z = 18:52:51 CST; 9 files +422/−23 —
// so this resolver is the contract the shader consumes:
// water.mat samples the RefractionPass texture with the
// plan this returns (see `WaterPrimRenderer.bindRefractionMap`
// / `EnvironmentRenderer.bindRefractionMap`, cycle 118),
// and the eta is now eye-side aware (1/1.33 above the
// surface, 1.33 below it). Trunk refs:
// `WaterPrimRefraction.kt` blob `5504fd3a` (4,810 B),
// `WaterPrimRefractionTest.kt` blob `61c94cd6`
// (4,574 B) — both SHAs recomputed and matching the
// API-reported file list. On macOS the shell-side seam
// lands with it (cycle 118): the plan is resolved per sync
// and the four uniforms ride the per-sync uniforms
// (`MacWaterPrimUniforms.refractionPlan`, region water's
// `syncRefractionPlan`), and both water kinds bind the
// pass texture (`bindRefractionMap`, identity-gated) —
// but mac-seed holds no `.mat` / `.filamat`, and no live
// world view renders the pass yet (O117.3), so no pixel
// changes on macOS until the world view lands (O87-1).
// The spec itself allows ignoring renderer-specific keys
// a renderer cannot support; the keys are parsed and
// resolved here so the pass can grow into them without a
// second parse. No `.mat` change, no filamat recompile —
// on the macOS side (the trunk recompiled water.filamat
// with matc 1.81).
//
// Trunk choices (the spec gives the keys and ranges but
// no formulas — the resolver pins them):
// - **R (refraction mode, `i` / `s`, default SIMPLE)**
//   — IOR mode bends the ray by Snell's law with
//   water's index of refraction (IOR = 1.33, eta =
//   1/1.33 air-to-water above the surface, 1.33
//   water-to-air below it — cycle 118, trunk
//   `11b5e5d2`: the resolver, not the shader, owns the
//   side, because the shader's refract() takes the
//   plan's eta straight); SIMPLE mode offsets the
//   sample by the wave normal scaled by the refraction
//   scale, with no Snell computation (eta is nil).
//   Absent R is SIMPLE: the simple offset is what a
//   first render-target pass can draw.
// - **a / b (refraction scale above / below water,
//   0–3)** — the offset scale for the sample. Which
//   one is active depends on which side of the surface
//   the eye is on: `a` above, `b` below
//   (`eyeBelowWater`). The values arrive already
//   resolved (description over EEP scaleAbove /
//   scaleBelow, see `MacWaterPrimRender.planFor`); the
//   EEP defaults are 0.0299 above / 0.2 below.
// - **D (refraction depth, 0.1–50 m, default 1.0)** —
//   the assumed depth of the water column the
//   refracted ray travels, for the fog/attenuation the
//   sample is put through. The spec gives no default
//   and EEP has none; 1.0 m is the shallow-water
//   default.
// - **P (dispersion, 0–1, default 0)** — the
//   per-channel spread of the sample offset:
//   `channelScales` is (1 + P, 1, 1 − P), so P = 0
//   samples all channels at the same offset (no split)
//   and P = 1 spreads red and blue to twice / zero
//   offset around green.
//
// Values are coerced to the spec ranges here as well as
// in the parser (`MacWaterPrim.swift` clamps a/b to
// 0...3, D to 0.1...50, P to 0...1 at parse), so the
// resolver is safe on raw floats — the same double
// coercion the trunk does.
//
// macOS parameters: this file is pure model code — no
// window, no menu bar, no entitlements touch it — so
// there is nothing to translate across the iOS/macOS
// parameter split; the per-sync application lives in
// `MacWaterPrimUniforms.make` in
// `MacWaterPrimRenderer.swift` (cycle 118, trunk
// `11b5e5d2`), which resolves the plan from the prim's
// already-resolved params every sync and carries it in
// the uniforms for the backend to apply onto the
// instance's `uRefractionOffset` / `uRefractionEta` /
// `uRefractionDispersion` / `uRefractionDepth` — the
// region water takes the same plan through
// `MacEnvironmentRenderer.syncRefractionPlan`. The plan
// is per-PRIM, one per marked prim per sync (the eye
// side is per camera, not per window — one driving
// camera per frame, the active/focused world view,
// when the renderer chunk consumes the plans). No live
// world view applies the uniforms yet (no world view
// feeding supplies — O87-1); the contract + seam are
// the spec both must satisfy when it lands, and the
// bind (`bindRefractionMap`, cycle 118) is the seam
// the world view's environment sync drives beside the
// cubemap bind.
//
// No Xcode compile exists on this VM — Apple proof pending.

/// The sampler for a screen-space refraction map
/// (cycle 136, trunk `a3349b9a` — `Materials.
/// clampLinearSampler`, `TextureSampler(LINEAR,
/// LINEAR, CLAMP_TO_EDGE)`). Pure value, no Filament:
/// the backend translates it onto its Metal sampler
/// when the material lands (O87-1). The single-level
/// offscreen target is why min is `linear` (no mip
/// chain to filter) and wrap is `clampToEdge` (no UV
/// wrap at the viewport edges).
struct MacRefractionSampler: Equatable {
    /// Minification filter.
    enum MinFilter: Equatable {
        /// No mipmaps — the target has one level.
        case linear
        /// Mipmapped — the general texture sampler, never
        /// for a refraction target.
        case linearMipmapLinear
    }
    /// Magnification filter.
    enum MagFilter: Equatable {
        case linear
    }
    /// UV wrap mode.
    enum WrapMode: Equatable {
        /// Clamp to the edge texel — refracted UVs near
        /// the viewport edges stay on this side.
        case clampToEdge
        /// Wrap to the opposite side — the bug this
        /// sampler fixes; never for `uRefractionMap`.
        case `repeat`
    }

    var minFilter: MinFilter
    var magFilter: MagFilter
    var wrapMode: WrapMode
    /// Mipmap levels in the sampled target (1 = a
    /// single-level offscreen target, no chain).
    var mipLevels: Int

    /// The refraction-map sampler: linear / linear /
    /// clamp-to-edge, one level. Every `uRefractionMap`
    /// bind on both water kinds uses this value.
    static let clampLinear = MacRefractionSampler(
        minFilter: .linear, magFilter: .linear,
        wrapMode: .clampToEdge, mipLevels: 1)
}

/// One prim's refraction parameters, ready for the
/// screen-sample pass. Trunk
/// `WaterPrimRefraction.RefractionPlan`.
struct MacWaterRefractionPlan: Equatable {
    /// Resolved mode (R, default SIMPLE).
    var mode: MacRefractionMode
    /// Active offset scale: `a` above the surface, `b`
    /// below it (0–3).
    var offsetScale: Float
    /// Assumed water depth for the refracted ray (D,
    /// 0.1–50 m).
    var depthMeters: Float
    /// Dispersion (P, 0–1).
    var dispersion: Float
    /// Eye-side-aware eta for IOR mode: 1/1.33 above
    /// the surface (air-to-water), 1.33 below it
    /// (water-to-air); nil for SIMPLE. Cycle 118, trunk
    /// `11b5e5d2` — the resolver, not the shader, owns
    /// the side.
    var eta: Float?
    /// Per-channel offset multipliers (r, g, b) from P:
    /// (1 + P, 1, 1 − P).
    var channelScales: [Float]
}

/// The :core refraction resolution for prim water
/// (cycle 112, trunk `WaterPrimRefraction`).
enum MacWaterRefractionContract {

    /// Water's index of refraction (Snell's law, air to
    /// water). Trunk `WaterPrimRefraction.IOR`.
    static let ior: Float = 1.33
    /// Default refraction depth (m) when D is absent —
    /// shallow water. Trunk
    /// `WaterPrimRefraction.DEFAULT_DEPTH_METERS`.
    static let defaultDepthMeters: Float = 1.0
    /// EEP default refraction scale above the surface
    /// (eep.ts `scaleAbove`). Trunk test's `eepAbove`.
    static let eepScaleAbove: Float = 0.0299
    /// EEP default refraction scale below the surface
    /// (eep.ts `scaleBelow`). Trunk test's `eepBelow`.
    static let eepScaleBelow: Float = 0.2
    /// The a/b offset-scale range (spec §3): 0–3.
    static let offsetScaleRange: ClosedRange<Float> = 0...3
    /// The D depth range (spec §3): 0.1–50 m.
    static let depthRange: ClosedRange<Float> = 0.1...50
    /// The P dispersion range (spec §3): 0–1.
    static let dispersionRange: ClosedRange<Float> = 0...1
    /// The screen-sample pass exists on the trunk
    /// (cycle 118, `11b5e5d2` — water.mat samples the
    /// RefractionPass texture) and the macOS seam for it
    /// exists (the pass scaffold, cycle 117, + the
    /// consumption seam, cycle 118) — but no live world
    /// view renders the pass yet (O117.3), so no pixel
    /// changes on macOS until the world view lands
    /// (O87-1).
    static let screenSamplePassExists = true
    /// water.mat consumes the plan on the trunk (cycle
    /// 118), and the macOS shell-side seam consumes it
    /// too — the plan is resolved per sync and the four
    /// uniforms ride the per-sync uniforms, and the pass
    /// texture is bound (`bindRefractionMap`). The Metal
    /// material file itself is still pending (O87-1):
    /// mac-seed holds no `.mat` / `.filamat`.
    static let surfaceConsumesRefraction = true
    /// underwater.mat has no surface to refract through
    /// and does not consume R/D/P — on the trunk or on
    /// macOS.
    static let underwaterConsumesRefraction = false

    /// The sampler every `uRefractionMap` bind uses
    /// (cycle 136, trunk `a3349b9a` — `Materials.
    /// clampLinearSampler`): `LINEAR` min / `LINEAR`
    /// mag / `CLAMP_TO_EDGE` wrap, one mip level. The
    /// refraction target is a single-level offscreen
    /// target, so `LINEAR` (not `LINEAR_MIPMAP_LINEAR`)
    /// matches it; `CLAMP_TO_EDGE` (not `REPEAT`)
    /// stops refracted UVs near the viewport edges from
    /// wrapping to the opposite side of the screen.
    /// The previous sampler — linear-mipmap-linear +
    /// repeat, the general texture sampler — must never
    /// bind `uRefractionMap` on either water kind
    /// (region water via `MacEnvironmentRenderer.
    /// bindRefractionMap`, prim water via
    /// `MacWaterPrimRenderer.bindRefractionMap`); both
    /// bind sites pass this value to their backend, and
    /// the backend applies it when the material lands
    /// (O87-1). The value is pure data — the Metal /
    /// Filament sampler object is the backend's work.
    static let refractionSampler = MacRefractionSampler.clampLinear

    /// Per-channel offset multipliers (r, g, b) from P:
    /// (1 + P, 1, 1 − P). P = 0 samples all channels at
    /// the same offset (no split); P = 1 spreads red and
    /// blue to twice / zero offset around green.
    static func channelScales(dispersion: Float) -> [Float] {
        [1 + dispersion, 1, 1 - dispersion]
    }

    /// Resolve the refraction plan.
    /// `refractionAbove` / `refractionBelow` are the
    /// already-resolved a/b scales (description over
    /// EEP); `mode` (R), `depth` (D) and `dispersion`
    /// (P) are the resolved description values (nil =
    /// key absent). `eyeBelowWater` picks which scale is
    /// active: the eye looks through the surface from
    /// above with `a`, from below with `b`. Trunk
    /// `WaterPrimRefraction.resolve`.
    static func resolve(
        refractionAbove: Float,
        refractionBelow: Float,
        mode: MacRefractionMode?,
        depth: Float?,
        dispersion: Float?,
        eyeBelowWater: Bool
    ) -> MacWaterRefractionPlan {
        let resolvedMode = mode ?? .simple
        let p = min(max(dispersion ?? 0, dispersionRange.lowerBound), dispersionRange.upperBound)
        return MacWaterRefractionPlan(
            mode: resolvedMode,
            offsetScale: min(max(eyeBelowWater ? refractionBelow : refractionAbove,
                                 offsetScaleRange.lowerBound),
                             offsetScaleRange.upperBound),
            depthMeters: min(max(depth ?? defaultDepthMeters,
                                 depthRange.lowerBound),
                             depthRange.upperBound),
            dispersion: p,
            eta: resolvedMode == .ior ? (eyeBelowWater ? ior : 1 / ior) : nil,
            channelScales: channelScales(dispersion: p))
    }

    /// The per-sync feed shape: resolve the plan from a
    /// prim's already-resolved params
    /// (`MacResolvedWaterParams` — description over EEP,
    /// see `MacWaterPrimRender.planFor`) and the eye
    /// side. The caller supplies `eyeBelowWater` from
    /// the camera-vs-level test — the same test as
    /// `MacWaterPrimRender.isEyeInsideVolume` (camera
    /// below the prim's water level means the eye looks
    /// through the surface from below, so `b` is
    /// active). `MacWaterPrimUniforms.make` calls this
    /// every sync (cycle 118, trunk `11b5e5d2`) and
    /// carries the plan in the per-sync uniforms for
    /// the backend to apply; until the world view lands
    /// (O87-1) nothing applies it and nothing on screen
    /// changes.
    static func refractionPlan(for params: MacResolvedWaterParams, eyeBelowWater: Bool) -> MacWaterRefractionPlan {
        resolve(
            refractionAbove: params.refractionAbove,
            refractionBelow: params.refractionBelow,
            mode: params.refractionMode,
            depth: params.refractionDepth,
            dispersion: params.dispersion,
            eyeBelowWater: eyeBelowWater)
    }
}

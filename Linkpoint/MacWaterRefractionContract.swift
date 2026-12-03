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
// not assumption): the trunk has NO screen sample and no
// render-target pass (no RenderTarget / readPixels
// anywhere in app/ or core/ — the only SwapChain is the
// surface one), so true refraction — sampling the scene
// behind the water, offset by the wave normal — cannot
// be drawn yet. This resolver is the CONTRACT the
// render-target pass will implement, not a shader
// change: water.mat and underwater.mat have no consumer
// for R/D/P/a/b today, and this chunk does not pretend
// otherwise. The same holds on macOS: there is NO
// screen-sample path and NO render-target pass here
// either (no Filament world view yet, O87-1), and no
// `.mat` on macOS consumes R/D/P/a/b. The spec itself
// allows ignoring renderer-specific keys a renderer
// cannot support; the keys are parsed and resolved here
// so the pass can grow into them without a second parse.
// No `.mat` change, no filamat recompile — on either
// side.
//
// Trunk choices (the spec gives the keys and ranges but
// no formulas — the resolver pins them):
// - **R (refraction mode, `i` / `s`, default SIMPLE)**
//   — IOR mode bends the ray by Snell's law with
//   water's index of refraction (IOR = 1.33, eta =
//   1/1.33 air-to-water); SIMPLE mode offsets the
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
// `macWaterPrimRefractionPlan` in
// `MacWaterPrimRenderer.swift`, whose plan feeds the
// macOS Filament-on-Metal backend's screen-sample pass
// when the world view lands (O87-1). The plan is
// per-PRIM, one per marked prim per sync (the eye side
// is per camera, not per window — one driving camera
// per frame, the active/focused world view, when the
// renderer chunk consumes the plans). No live caller
// resolves a plan yet (no world view feeding supplies
// — O94.4); the contract + seam are the spec both must
// satisfy when they land.
//
// No Xcode compile exists on this VM — Apple proof pending.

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
    /// Air-to-water eta for IOR mode (1/1.33); nil for
    /// SIMPLE.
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
    /// The screen-sample pass does NOT exist yet — on
    /// the trunk or on macOS — so no material consumes
    /// the plan today. The plan is the contract the
    /// pass will implement.
    static let screenSamplePassExists = false
    /// water.mat has no consumer for R/D/P/a/b today.
    static let surfaceConsumesRefraction = false
    /// underwater.mat has no consumer for R/D/P/a/b
    /// today either.
    static let underwaterConsumesRefraction = false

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
            eta: resolvedMode == .ior ? 1 / ior : nil,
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
    /// active). The screen-sample pass calls this every
    /// sync beside the underwater params; until it lands
    /// (O87-1) nothing calls it and nothing on screen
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

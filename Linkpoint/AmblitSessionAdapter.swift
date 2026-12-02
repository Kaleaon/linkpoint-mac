import Foundation
import simd

// MARK: - FIRST XCODE BUILD / WORLD-VIEW ITEM: the Filament application
//
// This adapter is written against the amblit bind as plain-Swift
// values on purpose: the live world view does not exist yet in the
// macOS shell (no Filament view, no `ViewerSession` constructed
// here — `ViewerSession.connect` is the session cycle's work, and
// the base Apple targets are UNVERIFIED). On the first Xcode build
// / the world-view landing, confirm in the world view only:
//   * the module name — Kotlin/Native derives it from the base
//     project name `linkpoint-base`, so it may arrive as
//     `LinkpointBase` or `linkpoint_base` (see
//     `MacViewerSession.swift` — the same open pin);
//   * the macosArm64 / macosX64 frameworks land in `Frameworks/`
//     (the `LinkpointBase.xcframework` reference already in the
//     project — confirm the macOS slices are inside it, not just
//     the iOS ones);
//   * `Sky.reflectionProbeAmbiance` — the base `Sky` gains it
//     when the trunk's session-262 wiring lands (Android
//     `Environment.kt:57`, parsed from
//     `reflection_probe_ambiance` / `reflectionProbeAmbiance`,
//     absent key → 1.0 auto-adjust, lerps in `blendSky`); until
//     the base framework exports it, the session cycle feeds the
//     asset value (or nil for auto-adjust) into `syncAmblit`
//     from the region environment — NEVER a Swift-side
//     re-derivation, and never a hardcoded 1.0 in the adapter
//     (the default lives in `MacAmblit.probeScaleForAsset`,
//     one place);
//   * the three per-frame uniforms on the lit materials —
//     `uAmblitGrey` (float), `uAmblitLightDir` (float3),
//     `uAmblitWeight` (float, the precomputed 1 − s, NOT the raw
//     probe scale: the CPU resolver owns the mix) — spelled
//     against the generated `LinkpointBase-Swift.h` header and
//     the world view's `.mat` parameter blocks, never guessed
//     from the Android JNI spellings. The wiring itself landed
//     in mirror cycle 59 (`Linkpoint/AmblitMaterial.swift` —
//     `MacLitAmblitMaterials.reamblit`, `macAmblitTerm`,
//     `macIblIntensity`, `macIblFingerprint`); the `.mat`
//     sources still land with the world-view chunk, and the doc
//     (`docs/AMBLIT-MACOS.md` §Wiring) carries the verbatim
//     GLSL to pin against.
//   * the IndirectLight intensity application: the world view
//     takes its intensity from `macIblIntensity(ambient,
//     probeScale)` (`AmblitMaterial.swift`, cycle 59 — the
//     probe-scale rule, superseding the Lumiya luminance×4
//     rule: base × s² probe weight, clamp [0, 4.0], no 0.05
//     floor on the result) and rebuilds the reflections
//     fingerprint with `macIblFingerprint` on the same sync,
//     so the intensity and the fingerprint can never disagree
//     about the mix. `indirectLightProbeWeight` below stays as
//     the s² weight for any call site that multiplies a base
//     intensity itself — it must agree with `macIblIntensity`
//     because both read the same `probeMixWeights`;
//   * the `postLightingColor` accumulation order: the amblit
//     term ACCUMULATES (`+=`) into `postLightingColor` AFTER
//     the projector block's plain `=` — it must never
//     overwrite the projector term, and `postLightingColor`
//     must still be assigned exactly once (the projector).
//     The trunk's shader contract is
//     `material.postLightingColor += vec4(amblitTerm, 0.0);`
//     with `amblitTerm = uAmblitGrey * amblitFactor *
//     uAmblitWeight * baseColor / π` — the macOS shell mirrors
//     it in `macAmblitTerm` (`AmblitMaterial.swift`, cycle 59),
//     and the `.mat` sources carry the same shape when they
//     land with the world-view chunk. The masked sibling's
//     fog-hook ordering vs `postLightingColor` is the s246
//     open flag (the trunk's masked `.mat` puts the amblit
//     accumulation before the fog hook — same slot as the
//     projector term, no new question).
//   * the noon brightness calibration is re-checked on device
//     after the wiring — the `iblIntensity` rule changes, so
//     the noon look is NOT assumed from the pre-amblit pins.
//
// Do NOT work around a missing base field by computing the
// probe scale or the grey in Swift from the sun ambient: shared
// behaviour travels via linkpoint-base, always. Do NOT express
// the amblit term as emissive (it feeds the bloom-threshold
// path — s258 `uGlow` — and amblit is dim irradiance, not
// emission) or as `ambientOcclusion` (it already carries the
// ORM occlusion and would scale the specular IBL too).
//
// macOS parameters: the adapter is per-SESSION, not per-window
// — one scene's amblit state is shared by every world-view
// window of that session (the same single-set shape as the
// glow and punctual-light adapters). No settings surface: the
// amblit follows the region's EEP sky and its cloud shadow.
// Selection is mouse-driven; nothing in amblit takes input.

/// The amblit half of the base session, behind a class the world
/// view drives once a session is connected. It owns the resolved
/// per-frame amblit bind for the current session — the renderer
/// remainder (the Filament Metal view's material uniforms +
/// IndirectLight intensity) reads `syncAmblit()` from here.
///
/// The sync runs on the ~1/s environment cadence, not per frame:
/// the bind only moves when the environment, the cloud shadow,
/// or the probe scale moves, so the apply is gated on the last
/// applied bind — the Android `WorldRenderer.syncEnvironment`
/// shape (the trunk's `Materials.reamblit` push, unconditional
/// on the dynamic-sky IBL flag — amblit is the analytic ambient
/// the viewer always applies).
///
/// Threading: the caller owns the thread (the session cycle
/// decides whether the world view updates this on the main actor
/// or a background queue). This adapter adds no thread of its
/// own. Written from the session cycle, read on the render
/// thread in `syncAmblit` — the same cross-thread shape as
/// Android `WorldRenderer`'s environment sync.
final class MacAmblitSessionAdapter {
    /// The amblit values last handed to the world view, or
    /// nothing before the first sync. One per session, shared by
    /// every world-view window of that session.
    private(set) var appliedBind: MacAmblitApply?

    /// Resolve the current per-frame amblit bind from the live
    /// environment and return it ONLY when it differs from the
    /// last applied bind — nil means "nothing to apply this
    /// cadence". The caller (the world view, on the ~1/s
    /// environment cadence) applies the returned bind — the
    /// three uniforms plus the s² IndirectLight weight — in one
    /// step; it never re-applies an unchanged bind.
    ///
    /// - Parameters:
    ///   - environment: the session's current
    ///     `MacEnvironmentLight` — its `sceneAmbient` (raw sky
    ///     ambient by day, moon ambient by night) is the
    ///     ambient input, its `lightDirection` rides as
    ///     `uAmblitLightDir`.
    ///   - cloudShadow: the sky's `cloud_shadow` (0..1), fed by
    ///     the session cycle from the region environment.
    ///   - probeScaleAssetValue: the sky asset's
    ///     `reflection_probe_ambiance` value, or nil when the
    ///     key is absent (legacy / auto-adjust sky → 1.0).
    ///     Fed by the session cycle from the region
    ///     environment; see the FIRST XCODE BUILD banner above
    ///     for the framework pin.
    ///
    /// The first call always returns the bind (nothing applied
    /// yet) — the view starts with no amblit uniforms set, so
    /// the first sync is a real apply, not a no-op.
    func syncAmblit(
        environment: MacEnvironmentLight,
        cloudShadow: Double,
        probeScaleAssetValue: Double?
    ) -> MacAmblitApply? {
        let probeScale = MacAmblit.probeScaleForAsset(probeScaleAssetValue)
        let bind = environment.amblitBind(cloudShadow: cloudShadow, probeScale: probeScale)
        let apply = MacAmblitApply(
            grey: Float(bind.grey),
            amblitWeight: Float(bind.amblitWeight),
            probeWeight: Float(bind.probeWeight),
            lightDirection: SIMD3<Float>(environment.lightDirection)
        )
        guard apply != appliedBind else { return nil }
        appliedBind = apply
        return apply
    }

    /// The IndirectLight intensity multiplier for the current
    /// applied bind: the s² probe weight (`probeWeight`), which
    /// the world view multiplies into its base intensity. Nil
    /// before the first sync — the view holds its pre-amblit
    /// intensity until then. Read alongside the bind from
    /// `syncAmblit` — the view applies both together, never one
    /// without the other, so the shader additive and the IBL
    /// intensity can never disagree about the mix.
    var indirectLightProbeWeight: Float? {
        appliedBind?.probeWeight
    }

    /// Forget the applied state — call on logout / session
    /// teardown so a fresh session re-applies from scratch
    /// instead of inheriting the previous session's bind.
    /// Does not touch any setting (there is no amblit setting).
    func reset() {
        appliedBind = nil
    }
}

/// The Filament-facing amblit bind: the three per-frame values
/// the lit materials need, at the precision the uniforms carry.
/// `grey` is `uAmblitGrey`, `amblitWeight` is `uAmblitWeight`
/// (the precomputed 1 − s), `probeWeight` is the s²
/// IndirectLight weight, `lightDirection` is `uAmblitLightDir`
/// (the scene light direction, Z up, towards the light).
struct MacAmblitApply: Equatable {
    var grey: Float
    var amblitWeight: Float
    var probeWeight: Float
    var lightDirection: SIMD3<Float>
}

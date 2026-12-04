import Foundation
import simd

// MARK: - Killer Frost water prims, region-water reflections bind (cycle 93)
//
// A framework-free Swift mirror of the Android trunk's region
// water bind — `EnvironmentRenderer.bindEnvironmentMap` (app,
// at remote main `84017d51`, tree `993924d9`; blob `c58130bc`,
// 45,209 B, :484–507) — grounded in design §6, W-3. Trunk refs:
// `hidden_files/c93-ref-android-mac/`
// (`commit-84017d51.json`, `EnvironmentRenderer.kt` blob
// `c58130bc`, `WorldRenderer.kt` blob `8691321d`,
// `WaterReflectionEnvTest.kt` blob `bf6f23d7` — all blob SHAs
// recomputed with `git hash-object` and matching the commit
// tree JSON exactly).
//
// This is the OTHER half of the cycle-91 bind: cycle 91
// mirrored the PRIM-water bind (`MacWaterPrimRenderer.
// bindEnvironmentMap`, via the pure resolver
// `MacEnvironmentMapBind.swift`) and pinned the region-water
// pairing as a call-site contract (D91-3) because there was no
// region-water bind to pair it with. This file IS that bind:
// the region water's `uEnvironmentMap` / `uUseEnvironmentMap`
// pair, beside the prim-water bind, fed by the same cubemap on
// the same ~1/s environment cadence (`MacWaterPrimSessionAdapter.
// syncEnvironmentMaps`, which drives both).
//
// The region bind is deliberately NOT refactored onto the
// cycle-91 resolver (T91-3): the trunk never refactored it
// either — the region water keeps its own `appliedEnvironmentMap`
// + `environmentMapEnabled` flag and its own inline policy,
// while the prim water goes through `resolveEnvironmentMapBind`.
// Two implementations of one policy exist on the trunk, and
// they exist here too, verbatim: the region bind's flag flips
// only on a real bind/unbind, never per sync (D-93-3), and a
// null bind after a null bind writes nothing. The base
// follow-up (BF-93-2) is to unify them in base, not to
// paper over the trunk's shape in the shell.
//
// macOS parameters: there is NO Filament world view in the shell
// yet (O85-1), so this file holds the pure half — the bind state
// machine — behind a `MacRegionWaterEnvironmentBackend` protocol
// the Filament Metal world view implements when it lands (the
// `MacWaterPrimRendererBackend` precedent: the shell computes
// values, the backend owns GPU handles). The region water's
// material instance starts with the white placeholder cubemap
// bound and the flag at 0 (the trunk's `init` block) — the
// backend applies that at creation, so the analytic
// `atmosphereColor` path is the reflection source until the
// first reflections texture binds. The same creation-time
// rule applies to the Y dynamic-waves gate (cycle 105,
// trunk `e32ae6d3`): the backend sets `uDynamicWaves` to 1
// explicitly when it creates the region water instance
// (`MacWaterDynamicWavesContract.regionWaterDynamicWaves`)
// — the region water has no description, so it is always
// animated — rather than relying on the `.mat` default
// (which matc's reflection does not expose). The prim water
// sets it per sync instead (`MacWaterPrimRenderer`).
// The same creation-time rule applies to the water layer
// (cycle 117, trunk `9ec76b87`): the backend builds the
// region water entity with layer mask water-only —
// `.layerMask(WATER_LAYER_SELECT, WATER_LAYER_VALUES)`
// (select 0x03, values 0x02, `MacWaterRenderLayers`) —
// when it creates the region water instance, so the
// region water never appears in the refraction pass's
// behind-water target, while the main View (which opts
// into the water layer) still draws it. The prim water
// takes the same assignment per entity
// (`MacWaterPrimRendererBackend.createWaterPrim` /
// `createWallPrim`).
//
// The water.mat contract this bind serves is pinned in
// `WaterReflectionEnvTest` (6 tests — see F93-4): the cubemap is
// declared `samplerCubemap`, sampled with the world-space
// `reflectDir` through `textureLod` at `uReflectionLod` with NO
// `env_mat` and NO sRGB decode (the cubemap is LINEAR), both
// reflection sources go through `toneMapSky`, and the analytic
// `atmosphereColor` path stays as the fallback behind
// `uUseEnvironmentMap`. mac-seed holds no `.mat` / `.filamat` —
// the contract exists as the backend protocol + parity spec
// until the world view brings a material (O87-1), never faked
// as a live material.
//
// The screen-space refraction consumption landed in cycle 118
// (`11b5e5d2` — this chunk IS the cycle-117 record's named
// next chunk, O117.1): `bindRefractionMap` below
// (identity-gated, the trunk's
// `EnvironmentRenderer.bindRefractionMap` — same
// `appliedRefractionMap` / `refractionMapEnabled` state shape
// as the cubemap bind, the flag flipping only on a real
// bind/unbind, never per sync) puts the RefractionPass colour
// texture on the region water instance, and
// `syncRefractionPlan` resolves the plan per sync from the
// EEP water's a/b scales with the SIMPLE defaults (mode null,
// depth null → 1.0 m, dispersion null → 0 — the region water
// has no description; the eye side from the camera below
// the region level) and forwards the four uniforms to the
// backend, set unconditionally every sync like the other
// water uniforms (the trunk's `EnvironmentRenderer` water
// block). The underwater variant has no surface to refract
// through and does not consume R/D/P. The known unverified
// points carry over from the trunk's .mat comment
// (O118.1–O118.2 — O118.3, stereo sampling the last
// mono-pass texture, closed in cycle 119 by the per-eye
// passes; the trunk's water.mat comment says the same).
// No live world view drives a bind or a
// sync yet (O87-1) — the seam is the spec the world view
// must satisfy when it lands.
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Backend

/// The Filament Metal side of the region water's environment
/// bind, owned by the future world view. The renderer calls this
/// on the ~1/s environment cadence; the backend owns the region
/// water's material instance and the white placeholder cubemap.
///
/// The trunk writes `waterMi.setParameter("uEnvironmentMap",
/// texture, sampler)` + `setParameter("uUseEnvironmentMap",
/// 1f/0f)` directly; here the backend owns the material instance,
/// so the renderer forwards the resolved pair through this one
/// method: a non-nil `texture` binds that cubemap (cast to the
/// backend's Filament Metal texture type) and sets the flag to
/// `useEnvironmentMap`; a nil `texture` restores the white
/// placeholder cubemap. Called only when the texture identity
/// moved — the no-change verdict writes nothing.
protocol MacRegionWaterEnvironmentBackend: AnyObject {
    /// Apply one resolved reflections-cubemap bind to the
    /// region water's material instance: bind `texture` to
    /// `uEnvironmentMap` (nil restores the white placeholder
    /// cubemap) and set `uUseEnvironmentMap` to 1 when
    /// `useEnvironmentMap` is true, 0 when false.
    func applyRegionEnvironmentMap(texture: AnyObject?, useEnvironmentMap: Bool)
    /// Apply one refraction-texture bind to the region
    /// water's material instance (cycle 118, trunk
    /// `11b5e5d2` — the trunk's
    /// `EnvironmentRenderer.bindRefractionMap`): bind
    /// `texture` to `uRefractionMap` (nil restores the
    /// white placeholder texture) and set
    /// `uUseRefraction` to 1 when `useRefraction` is
    /// true, 0 when false. Called only when the texture
    /// identity moved — the renderer's identity gate,
    /// never per sync. The texture is bound as sampler
    /// binding 4 in the trunk's recompiled water.filamat
    /// (matc 1.81, v81 unlit); the macOS backend binds it
    /// onto the same `uRefractionMap` sampler when the
    /// material lands (O87-1). The sampler is
    /// `MacRefractionSampler.clampLinear` (cycle 136,
    /// trunk `a3349b9a` — `Materials.
    /// clampLinearSampler`): linear / linear /
    /// clamp-to-edge, one mip level — the single-level
    /// offscreen target must never be sampled with the
    /// repeating mipmap sampler, or refracted UVs near
    /// the viewport edges wrap to the opposite side.
    func applyRegionRefractionMap(texture: AnyObject?, useRefraction: Bool, sampler: MacRefractionSampler = .clampLinear)
    /// Apply one resolved R/D/P plan to the region water's
    /// material instance (cycle 118, trunk `11b5e5d2` —
    /// the trunk's `EnvironmentRenderer` water block):
    /// `plan.offsetScale` onto `uRefractionOffset`,
    /// `plan.eta ?? 0` onto `uRefractionEta`,
    /// `plan.dispersion` onto `uRefractionDispersion`,
    /// `plan.depthMeters` onto `uRefractionDepth`.
    /// Called unconditionally every environment sync —
    /// the shader only reads them while `uUseRefraction`
    /// is 1 (see `bindRefractionMap`).
    func applyRegionRefractionPlan(_ plan: MacWaterRefractionPlan)
}

// MARK: - Renderer

/// The region water's reflections-cubemap bind (design §6, W-3;
/// the class2 single-`environmentMap` form). Mirrors the trunk's
/// `EnvironmentRenderer.bindEnvironmentMap` + its
/// `appliedEnvironmentMap` / `environmentMapEnabled` state.
final class MacEnvironmentRenderer {
    private let backend: MacRegionWaterEnvironmentBackend

    /// Reflections cubemap currently bound to the region water's
    /// `uEnvironmentMap`, by texture identity — the cubemap is
    /// rebuilt as a fresh texture object when the SH fingerprint
    /// moves, so an identity check is the rebind trigger. Nil
    /// while the analytic path is in use; the flag flips only on
    /// a real bind/unbind, never per sync. The handle is opaque
    /// here (the backend casts it to its Filament Metal texture
    /// type). The region water starts with the white placeholder
    /// bound and the flag at 0 (the trunk's `init` block) — the
    /// backend applies that at creation.
    private var appliedEnvironmentMap: AnyObject? = nil

    /// Whether the region water currently samples the cubemap
    /// (`uUseEnvironmentMap` 1). Flips only on a real bind
    /// (false → true) or a real unbind (true → false) — never
    /// per sync, never on a no-change verdict.
    private(set) var environmentMapEnabled = false

    /// Refraction texture currently bound to the region
    /// water's `uRefractionMap`, by texture identity
    /// (cycle 118, trunk `11b5e5d2`): the RefractionPass
    /// colour texture (the scene behind the water, water
    /// entities excluded). Same identity-gated pattern as
    /// the cubemap bind — the pass rebuilds its target as
    /// a fresh Texture object on resize, so an identity
    /// check is the rebind trigger. Nil until the first
    /// resize, so the region water keeps the analytic
    /// refracted colour until then. The handle is opaque
    /// here (the backend casts it to its Filament Metal
    /// texture type). The region water starts with the
    /// white placeholder bound and the flag at 0 (the
    /// trunk's `init` block) — the backend applies that
    /// at creation.
    private var appliedRefractionMap: AnyObject? = nil

    /// Whether the region water currently samples the
    /// refraction texture (`uUseRefraction` 1). Flips
    /// only on a real bind (false → true) or a real
    /// unbind (true → false) — never per sync, never on
    /// a no-change verdict.
    private(set) var refractionMapEnabled = false

    init(backend: MacRegionWaterEnvironmentBackend) {
        self.backend = backend
    }

    /// Bind the reflections cubemap into the region water
    /// (design §6, W-3). The caller is the world view's
    /// environment sync, after the reflections rebuild in the
    /// same sync (`MacWaterPrimSessionAdapter.
    /// syncEnvironmentMaps`): `texture` is the session's
    /// reflections cubemap (`MacReflectionsManager.reflections`),
    /// or nil when the cubemap was torn down (dynamic-sky IBL
    /// flag off) or never built (format unsupported). A null
    /// bind restores the white placeholder and flips the flag
    /// back to 0, so the analytic path resumes. Rebinds only
    /// when the texture identity moves — the cubemap rebuilds
    /// as a fresh texture object when the SH fingerprint moves,
    /// and the same object is passed every sync in between.
    /// The water therefore uses the previous sync's cubemap for
    /// one sync after a rebuild (the environment update already
    /// ran) and the analytic path on the first sync — the same
    /// sky either way, no pop.
    func bindEnvironmentMap(_ texture: AnyObject?) {
        if texture === appliedEnvironmentMap { return }
        if let texture {
            backend.applyRegionEnvironmentMap(texture: texture, useEnvironmentMap: true)
            if !environmentMapEnabled { environmentMapEnabled = true }
        } else if environmentMapEnabled {
            backend.applyRegionEnvironmentMap(texture: nil, useEnvironmentMap: false)
            environmentMapEnabled = false
        }
        appliedEnvironmentMap = texture
    }

    /// Bind the refraction texture into the region water
    /// (cycle 118, trunk `11b5e5d2` — the trunk's
    /// `EnvironmentRenderer.bindRefractionMap`). The caller
    /// is the world view's environment sync, beside the
    /// cubemap bind (`MacWaterPrimSessionAdapter.
    /// syncRefractionMaps`, the trunk's
    /// `WorldRenderer.syncEnvironment` hunk), so both water
    /// kinds always see the same texture: `texture` is the
    /// world view's `MacRefractionPass` colour texture, or
    /// nil before the first resize. A null bind leaves the
    /// analytic path in place (the flag stays 0, so the
    /// texture is never read). Rebinds only when the
    /// texture identity moves — the pass rebuilds its
    /// target as a fresh texture object on resize, and the
    /// same object is passed every sync in between.
    /// The bind uses `MacRefractionSampler.clampLinear`
    /// (cycle 136, trunk `a3349b9a`): linear / linear /
    /// clamp-to-edge, one mip level — never the
    /// repeating mipmap sampler, or refracted UVs near
    /// the viewport edges wrap to the opposite side.
    func bindRefractionMap(_ texture: AnyObject?) {
        if texture === appliedRefractionMap { return }
        if let texture {
            backend.applyRegionRefractionMap(texture: texture, useRefraction: true, sampler: .clampLinear)
            if !refractionMapEnabled { refractionMapEnabled = true }
        } else if refractionMapEnabled {
            backend.applyRegionRefractionMap(texture: nil, useRefraction: false, sampler: .clampLinear)
            refractionMapEnabled = false
        }
        appliedRefractionMap = texture
    }

    /// Resolve the region water's R/D/P plan for one sync
    /// (cycle 118, trunk `11b5e5d2` — the trunk's
    /// `EnvironmentRenderer` water block): the region water
    /// has no description, so the plan is the EEP water's
    /// a/b scales with the SIMPLE defaults (mode nil,
    /// depth nil → 1.0 m, dispersion null → 0); the eye
    /// side (camera below the region level) picks the
    /// active scale. Pure — the backend applies the plan
    /// through `applyRegionRefractionPlan` when the world
    /// view drives `syncRefractionPlan` every environment
    /// sync.
    static func refractionPlan(
        eep: MacEepWater,
        cameraHeight: Float,
        waterHeight: Float
    ) -> MacWaterRefractionPlan {
        MacWaterRefractionContract.resolve(
            refractionAbove: Float(eep.scaleAbove),
            refractionBelow: Float(eep.scaleBelow),
            mode: nil,
            depth: nil,
            dispersion: nil,
            eyeBelowWater: cameraHeight < waterHeight)
    }

    /// Resolve the region water's R/D/P plan for this sync
    /// and forward it to the backend (cycle 118, trunk
    /// `11b5e5d2`): set unconditionally every environment
    /// sync like the other water uniforms; the shader only
    /// reads them while `uUseRefraction` is 1 (see
    /// `bindRefractionMap`). The underwater variant has no
    /// surface to refract through and does not consume
    /// R/D/P.
    func syncRefractionPlan(
        eep: MacEepWater,
        cameraHeight: Float,
        waterHeight: Float
    ) {
        backend.applyRegionRefractionPlan(Self.refractionPlan(
            eep: eep, cameraHeight: cameraHeight, waterHeight: waterHeight))
    }
}

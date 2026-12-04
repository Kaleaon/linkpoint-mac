import Foundation
import simd

// MARK: - Killer Frost water prims, draw half (cycle 87)
//
// A framework-free Swift mirror of the Android trunk's draw half
// (landed remote main `7e523fd1`, "feat(app): Killer Frost water
// prims — draw surface water, hide marked prim faces", parent
// `36ff94f7`, tree `49d47df3`, committed 2026-12-03T04:05:29Z;
// 5 files +453/−21), grounded in the format doc
// `~/workspace/user/files/water-prims-format.md` §4. Trunk refs:
// `hidden_files/c87-ref-android/` (commit + compare JSONs,
// `WaterPrimRenderer.kt` blob `18e66eca`,
// `WaterPrimRender.kt` blob `d1707145`,
// `WaterPrimRenderTest.kt` blob `96518a16`).
//
// The trunk's draw half is three pieces, mirrored here as three
// macOS pieces:
//
//   1. `WaterPrimRender.surfaceFootprint` — in
//      `MacWaterPrimRender.swift` (cycle 87): the surface faces'
//      triangles in world XY at z = 0.
//   2. `WaterPrimRenderer` (this file) — one water entity per
//      marked prim, its footprint geometry with its own water
//      material instance, driven by the plan's resolved params.
//   3. `WorldRenderer.syncWaterPrims` + the
//      INVISIBLE_APPEARANCE hide in `refreshTextures` — the
//      per-sync reconcile + hide; the macOS shape is
//      `MacWaterPrimRenderer.sync` + `hiddenLocalIds(localIds:)`
//      below, wired by the future world view (O87-1).
//
// macOS parameters: there is NO Filament world view in the shell
// yet (SessionView: "Honest while the Filament world view is
// unwired", O85-1), so this file holds the pure half — the entry
// shape, the per-sync uniform computation, and the reconcile
// state machine — behind a `MacWaterPrimRendererBackend`
// protocol the Filament world view implements when it lands
// (the `MacWaterFogBackend` / `FilamentLights` precedent: the
// shell computes values, the backend owns GPU handles). The
// renderer class tracks handles + footprint positions only;
// the backend owns the texture cache, so the normal-map
// id-gating (`uUseNormalMap` flips to 1 once the resolved map
// has uploaded) lives in the backend, against its own cache —
// the trunk keeps that gate in the renderer only because it
// owns `gpuTextures` there.
//
// The plan cache is per-SESSION, not per-window (the cycle-85
// shape): one drawn set per session, shared by every world-view
// window of that session. One driving camera per frame (the
// active/focused world view) when the renderer chunk consumes
// the plans. Keyboard/mouse picking stays untouched: the prim
// stays in the scene graph for picking — only its faces are
// hidden — so the hide must never remove the pickable
// (format §4).
//
// NOT done here, by the trunk's own design note in
// `WaterPrimRenderer.kt` (and recorded in
// `docs/WATER-PRIMS-MACOS.md`): nothing is left undone — the
// underwater variant landed in cycle 92 (`84017d51`):
// `isEyeInsideVolume` in `MacWaterPrimRender.swift` decides the
// eye-inside flag at plan time, `Entry.underwater` carries it,
// and this file swaps each prim's surface to its own
// underwater material instance while the eye is inside (unless
// the description sets `U0`), with the finite-box walls taking
// the same modified fog density. The reflections cubemap bind
// landed in cycle 91 (`0985e441`): [bindEnvironmentMap]
// (same policy as the region water's, design §6 W-3) puts the
// reflections texture on every live prim-water instance, and a
// prim created after the cubemap landed starts in the bound
// state — see `MacEnvironmentMapBind.swift` for the pure
// resolver. The cubemap SOURCE landed in cycle 93
// (`84017d51`): `MacDynamicCubemap.swift` generates it,
// `MacReflectionsManager.swift` owns the texture + skybox and
// gates rebuilds on the SH fingerprint (answering trap T91-2:
// the manager ALWAYS builds a fresh texture object per rebuild,
// never re-uploads in place), `MacEnvironmentRenderer.swift`
// is the region-water bind counterpart beside this prim-water
// bind, and `MacWaterPrimSessionAdapter.syncEnvironmentMaps`
// drives both binds on the teardown-null AND rebuild branches
// (D91-3 closed). The S/W/O renderer keys landed in cycle 94
// (`1e424b26`): `MacWaterPrimWind.swift` resolves the time
// scale S onto uTime and the wind speed W / wind rotation O
// onto the wave directions, and `MacWaterPrimUniforms.make`
// below applies it per sync — with no keys the resolved
// values are exactly the yaw-only values from before. The
// W/O material consumer contract landed in cycle 95
// (`1e424b26`, water.mat unchanged): `MacWaterPrimMaterialContract.swift`
// pins the uniform names + types, the normal-map scroll
// computation (`uWaveDir * t * coeff`, `t = uTime * 0.5`),
// and the analytic-fallback boundary the future Filament
// water material must satisfy. The T turbulence consumer
// landed in cycle 96 (`20ed5243`): `MacWaterTurbulenceContract.swift`
// pins `uTurbulence` (float, 0-1, default 0) — the (1 + T)
// boost on the 0.4/0.6 small-wave weights in the
// normal-mapped path and on the analytic slope in the
// fallback, T = 0 reproducing today's surface exactly —
// and `MacWaterPrimUniforms.make` below feeds it per sync
// (`turbulence: p.turbulence ?? 0`, the macOS shape of the
// trunk's `p.turbulence ?: 0f`); the region water never
// sets it, and the underwater variant and the walls do
// not consume it. The Y dynamic-waves gate landed in cycle 105
// (`e32ae6d3`): `MacWaterDynamicWavesContract.swift`
// pins `uDynamicWaves` (float, 0/1, default 1) — the wave-time gate in
// both water.mat paths, Y = 0 freezing the wave field at its t = 0 shape
// while the displacer wake keeps animating (it reads raw uTime) —
// and `MacWaterPrimUniforms.make` below feeds it per sync
// (`dynamicWaves: p.dynamicWaves == false ? 0 : 1`, the macOS shape of the
// trunk's `if (p.dynamicWaves == false) 0f else 1f`); the region water
// instance sets it to 1 explicitly at creation, and the underwater
// variant does not consume it. The C caustics shimmer landed in cycle 109
// (`73c9bdb6`): `MacWaterCausticsContract.swift`
// pins `uCaustics` (float, 0-10, default 0) — the surface-caustic
// brightening of the refracted colour from the final post-wake normal,
// one site after both wave paths, C = 0 reproducing today's colour
// exactly — and `MacWaterPrimUniforms.make` below feeds it per sync
// (`caustics: p.caustics ?? 0`, the macOS shape of the trunk's
// `p.caustics ?: 0f`); the region water never sets it, and the underwater
// variant does not consume it. The V volumetric lighting landed in cycle 111
// (`09a2beda`): `MacWaterVolumetricContract.swift`
// pins `uLightDir` (float3, the sun direction) + `uVolumetric` (float, 0/1,
// default 0) — the sun-direction brightening of the underwater fog,
// `volumetric = max(dot(view, lightDir), 0)^2`, the fog term scaled by
// `1 + V * volumetric` behind the `V > 0.5` gate, refracted tint untouched,
// V = 0 today's fog exactly — and `macWaterPrimUnderwaterParams` below feeds
// both per sync (`lightDirection: light.lightDirection`,
// `volumetric: feedValue(p.volumetricLighting)`, the macOS shape of the
// trunk's `if (p.volumetricLighting == true) 1f else 0f` beside the
// `uLightDir` set); the region water never sets either, and the surface
// water.mat and the walls do not consume V. The R/D/P refraction
// resolution landed in cycle 112 (`d7fb4747`):
// `MacWaterRefractionContract.swift` pins the resolver — mode R
// (default SIMPLE, IOR eta 1/1.33), active offset scale a/b by eye
// side (EEP defaults 0.0299 / 0.2), depth D (default 1.0 m), dispersion
// P (channel scales 1+P / 1 / 1−P) — and `macWaterPrimRefractionPlan`
// below resolves the plan from the prim's already-resolved params
// every sync; the plan was contract-only, RESOLVED not consumed,
// until cycle 118 (`11b5e5d2`) landed the shader consumption
// (see the cycle-118 note below) — the screen-sample pass now
// exists on the trunk and the macOS seam consumes the plan per
// sync. The render-target pass scaffold landed in cycle
// 117 (`9ec76b87`): `MacWaterRenderLayers.swift` pins the water
// layer (bit 1 — renderables default to layer 0, Views show
// layer 0 by default, so both Views opt explicitly: the main
// View shows layer 0 + water, the refraction View shows layer
// 0 only) and `MacRefractionPass.swift` holds the second-View /
// half-res offscreen-target shape (the R/D/P plan above is what
// its texture will be sampled with — the shader consumption is
// the next chunk, O117.1); the backend builds every water entity
// on the water layer only (see `createWaterPrim` /
// `createWallPrim` below), so the refraction pass never sees
// water in the behind-water target. Scaffold only — no pixel
// changes on either side. The screen-space refraction
// consumption landed in cycle 118 (`11b5e5d2` — this
// chunk IS the cycle-117 record's named next chunk,
// O117.1): the `uRefractionMap` / `uUseRefraction` /
// `uRefractionOffset` / `uRefractionEta` /
// `uRefractionDispersion` / `uRefractionDepth` uniform
// contract (`MacWaterPrimMaterialContract`, the trunk's
// `water.mat` block verbatim — screen UV, SIMPLE
// wave-normal / IOR Snell offset, per-channel
// dispersion spread, depth fog toward the analytic
// tint, gated on `uUseRefraction > 0.5`, caustics
// still modulating the sampled colour) +
// `bindRefractionMap` below (identity-gated, the
// cubemap-bind pattern — the trunk's
// `WaterPrimRenderer.bindRefractionMap`, with the
// region water's bind beside it in
// `MacEnvironmentRenderer`) + the per-sync plan
// resolution (`MacWaterPrimUniforms.refractionPlan`,
// resolved in `make` every sync — the eye side picks
// the active a/b scale and inverts the IOR eta under
// the surface, cycle 118's eye-side-aware eta) +
// `MacWaterPrimSessionAdapter.syncRefractionMaps`
// driving both binds from the world view's environment
// sync beside the cubemap binds (the trunk's
// `WorldRenderer.syncEnvironment` hunk). The known
// unverified points carry over from the trunk's .mat
// comment (O118.1–O118.3): possible double
// tone-mapping of the sample, the transparent-blend
// ghost at low opacity, stereo sampling the last
// mono-pass texture. No live world view applies the
// uniforms or drives a bind yet (O87-1) — the seam is
// the spec the world view must satisfy when it lands.
// The analytic four-wave fallback port
// landed in cycle 97 (`20ed5243`, the same trunk commit
// — D96-3, the Windows bridge has no analytic fallback
// at all): `MacWaterAnalyticFallbackContract.swift`
// pins the four-wave tables (`uFrequency` / `uPhase` /
// `uAmplitude` / `uDirection01` / `uDirection23`, the
// same values the uniforms below already carry),
// the footprint fade, the slope loop, the (1 + T)
// factor (via the cycle-96 `scaledSlope`), the analytic
// fresnel, and the wake exclusion (wake AFTER both
// branches, NEVER scaled by T) — the contract the
// future Filament water material must satisfy for the
// `uUseNormalMap <= 0.5` path. The finite-box side walls landed in cycle 88
// (`b8e4fb27`): one `prim_blend` entity per finite-box prim,
// tinted with the face-0 colour/alpha, lit by the live
// lighting, and fogged by the prim's own water — see
// `MacWaterPrimWallFog` + `syncWall` below. The displacer cuts
// landed in cycle 89 (`dedb0723`): each prim water instance
// takes the PRIMS/BOTH cuts straddling its own level
// (`displacerSlots` in the per-sync uniforms, packed by
// `MacWaterDisplacerSlots` below), and the region water takes
// the REGION/BOTH cuts through the session adapter's
// `regionDisplacerSlots(waterLevel:)` — the displacer prim's
// own faces stay drawn and it stays pickable. The trunk labels
// the whole draw half unverified until a device/CI run proves
// it; the macOS half is likewise unproven on screen (O87-1).
//
// No Xcode compile exists on this VM — Apple proof pending.

// MARK: - Entry

/// One drawn water prim: the plan, its footprint, and the prim's
/// world rotation. Trunk `WaterPrimRenderer.Entry`: the
/// description's wave directions are prim-local (format §3,
/// "rotates with prim yaw") and must be rotated into world frame
/// before they reach the shader's world-XY scroll.
struct MacWaterPrimRendererEntry: Equatable {
    var plan: MacWaterPrimPlan
    var geometry: MacWaterPrimRender.MacWaterPrimSurfaceGeometry
    /// The prim's world rotation (the linkset-resolved yaw).
    var rotation: MacWaterQuat
    /// The finite-box side walls (empty unless the plan is a
    /// finite box). Trunk `WaterPrimRenderer.Entry.walls`
    /// (cycle 88, `b8e4fb27`); defaults empty so entries built
    /// before the wall seam existed keep compiling.
    var walls: MacWaterPrimWallGeometry = MacWaterPrimWallGeometry()
    /// Whether the eye is inside this prim's water volume —
    /// ray parity against the mesh plus below the water level,
    /// decided in `MacWaterPrimRender.isEyeInsideVolume` at
    /// plan time (the trunk's `WorldRenderer.syncWaterPrims`,
    /// while the mesh is in hand). The renderer swaps this
    /// prim's surface to the underwater variant while this is
    /// true, unless the description sets `U0`. Trunk
    /// `WaterPrimRenderer.Entry.underwater` (cycle 92,
    /// `84017d51`); defaults false so entries built before
    /// the underwater seam existed keep compiling.
    var underwater: Bool = false

    /// The effective underwater state for this entry: the eye
    /// is inside the prim's water volume, unless the
    /// description sets `U0` (format §3, underwater effect off
    /// for this prim). An absent `U` leaves the effect on —
    /// the region/parcel EEP water has no such toggle to fall
    /// back to. Trunk `WaterPrimRenderer.isUnderwaterEffect`
    /// (cycle 92, `84017d51`).
    var isUnderwaterEffect: Bool {
        underwater && params?.underwaterEffect != false
    }

    /// The plan's object id, if the plan is `.water` and carries one.
    var objectId: UUID? {
        if case let .water(id, _, _, _, _, _, _) = plan { return id }
        return nil
    }

    /// The plan's resolved params, if the plan is `.water`.
    var params: MacResolvedWaterParams? {
        if case let .water(_, _, _, p, _, _, _) = plan { return p }
        return nil
    }

    /// The plan's water level, if the plan is `.water`.
    var waterLevel: Float? {
        if case let .water(_, _, level, _, _, _, _) = plan { return level }
        return nil
    }
}

// MARK: - Atmosphere (shared uniforms)

/// The shared atmosphere uniforms (the `uBlueHorizon` …
/// `uSunMoonGlow` parameters all the `.mat` files take). Trunk
/// `EnvironmentRenderer.setAtmosphereUniforms` (cycle 87,
/// `7e523fd1`): lifted out of the region-water path so the sky,
/// cloud, region-water, and water-prim instances can never
/// disagree. The macOS shell has NO sky-sample surface yet —
/// no `blueHorizon` / `hazeHorizon` / `densityMultiplier`
/// anywhere in the shell — so there is nothing to lift here:
/// this value type carries the block, the caller supplies it
/// from the region water/sky sample when that feed lands
/// (BF-87-3), and the backend applies it when present. Until
/// then the per-prim uniforms below are complete on their own.
struct MacWaterPrimAtmosphere: Equatable {
    var blueHorizon: SIMD3<Double>
    var blueDensity: SIMD3<Double>
    var ambient: SIMD3<Double>
    var sunlight: SIMD3<Double>
    var glow: SIMD3<Double>
    var lightNorm: SIMD3<Double>
    var hazeHorizon: Double
    var hazeDensity: Double
    var densityMultiplier: Double
    var maxY: Double
    var cloudShadow: Double
    var sunUp: Bool
    var sunMoonGlow: Double
}

// MARK: - Per-sync uniforms

/// The per-sync uniform values for one drawn water prim: the
/// pure computation half of the trunk's
/// `WaterPrimRenderer.updateUniforms` (cycle 87, `7e523fd1`),
/// computed from the entry's plan, the scene light
/// (`MacEnvironmentLight`), the driving camera, and the frame
/// clock. The backend binds these onto its material instance;
/// the values are plain data so the vectors can pin them
/// without a GPU.
struct MacWaterPrimUniforms: Equatable {
    /// Face-0 colour is the water's fog tint (format §2); the fog
    /// density is the clarity-derived one — the same
    /// `uFogColor` / `uFogDensity` pair the region water takes
    /// from its EEP water.
    var fogColor: MacWaterRgb
    var fogDensity: Float
    var fresnelScale: Float
    var fresnelOffset: Float
    /// `uLightDir` / `uLightColor` from the scene light.
    var lightDirection: SIMD3<Float>
    var lightColor: SIMD3<Float>
    /// Water ambient (design §6, E-6): the RAISED sunAmbient —
    /// the trunk's flat analogue of the viewer's raised amblit
    /// for water. `sunAmbient` by day, `moonAmbient` by night.
    var surfaceAmbient: SIMD3<Float>
    var cameraPosition: SIMD3<Float>
    var timeSeconds: Float
    var pixelAngle: Float
    /// `uWaterHeight`: the plan's level — the material's vertex
    /// stage lifts every footprint vertex to this height.
    var waterHeight: Float
    /// Prim-local wave directions (format §3) rotated into world
    /// frame by the prim's yaw, then by the wind rotation O, then
    /// scaled by the wind speed W — the shader scrolls on world
    /// XY. Resolved per sync by `MacWaterPrimWind` (cycle 94,
    /// trunk `1e424b26`); with no S/W/O keys these are the
    /// yaw-only values the renderer computed before. The
    /// material-side scroll they drive is pinned in
    /// `MacWaterPrimMaterialContract` (cycle 95, trunk
    /// water.mat blob `293ad0ba`).
    var waveDirection1: SIMD2<Float>
    var waveDirection2: SIMD2<Float>
    /// `uTurbulence` — the description's T turbulence
    /// (format §3, 0-1), resolved per sync in `make` as
    /// `p.turbulence ?? 0` (cycle 96, trunk `20ed5243`,
    /// the macOS shape of the trunk's
    /// `p.turbulence ?: 0f`). The backend applies it onto
    /// the instance's `uTurbulence` every sync; absent
    /// means 0 means today's surface exactly. The material
    /// side of the boost — (1 + T) on the 0.4/0.6
    /// small-wave weights, (1 + T) on the analytic slope —
    /// is pinned in `MacWaterTurbulenceContract`.
    var turbulence: Float
    /// `uDynamicWaves` — the description's Y dynamic waves
    /// (format §3, 0/1), resolved per sync in `make` as
    /// `p.dynamicWaves == false ? 0 : 1` (cycle 105, trunk
    /// `e32ae6d3`, the macOS shape of the trunk's
    /// `if (p.dynamicWaves == false) 0f else 1f`). The
    /// backend applies it onto the instance's
    /// `uDynamicWaves` every sync; absent means 1 means
    /// today's animated surface. Y = 0 freezes the wave
    /// field at its t = 0 shape in BOTH water.mat paths
    /// (the normal-mapped wave time and the analytic
    /// phase are both gated) while the displacer wake
    /// keeps animating — it reads raw uTime. The material
    /// side of the gate is pinned in
    /// `MacWaterDynamicWavesContract`.
    var dynamicWaves: Float
    /// `uCaustics` — the description's C caustics
    /// (format §3, 0-10), resolved per sync in `make` as
    /// `p.caustics ?? 0` (cycle 109, trunk `73c9bdb6`,
    /// the macOS shape of the trunk's
    /// `p.caustics ?: 0f`). The backend applies it onto
    /// the instance's `uCaustics` every sync; absent
    /// means 0 means today's refracted colour exactly.
    /// C brightens ONLY the refracted colour, from the
    /// final post-wake normal, at ONE site after both
    /// wave paths (`caustic = pow(clamp((1 - normal.z) *
    /// 4, 0, 1), 2)`, `refracted *= 1 + C/10 * caustic`);
    /// C = 10 doubles the refracted colour at full tilt.
    /// The material side is pinned in
    /// `MacWaterCausticsContract`. The region water never
    /// sets it, and the underwater variant and the walls
    /// do not consume it.
    var caustics: Float
    /// The resolved R/D/P refraction plan for this prim
    /// (cycle 118, trunk `11b5e5d2`): the mode (R), the
    /// active offset scale (a above the surface, b below
    /// it), the assumed depth D, the dispersion P, the
    /// eye-side-aware IOR eta (1/1.33 above, 1.33 below,
    /// nil for SIMPLE), and the per-channel scales
    /// (1+P, 1, 1−P). Resolved per sync in `make` via
    /// `macWaterPrimRefractionPlan` (the eye side from
    /// the camera-vs-level test, the same test as
    /// `MacWaterPrimRender.isEyeInsideVolume`); the
    /// backend applies it onto the instance's
    /// `uRefractionOffset` / `uRefractionEta` /
    /// `uRefractionDispersion` / `uRefractionDepth`
    /// every sync, set unconditionally like the other
    /// water uniforms — the shader only reads them while
    /// `uUseRefraction` is 1 (see `bindRefractionMap`).
    /// The underwater variant does not consume R/D/P
    /// (no surface to refract through), and the walls
    /// do not consume them either. The material side of
    /// the sample — screen UV, SIMPLE wave-normal /
    /// IOR Snell offset, dispersion spread, depth fog
    /// toward the analytic tint, the `uUseRefraction >
    /// 0.5` gate — is pinned in
    /// `MacWaterPrimMaterialContract`.
    var refractionPlan: MacWaterRefractionPlan
    /// `uNormalScaleMap` — the description's wavelet normal scale.
    var normalScale: [Float]
    /// PBR glint (design §6, water bullet; session 249, E-4):
    /// the effective roughness (2x the blurMultiplier setting),
    /// the probe mip level, and the WATER_SPECULAR colour.
    var roughness: Float
    var reflectionLod: Float
    var specular: SIMD3<Float>
    /// The description's normal map: the backend binds it in both
    /// slots (no cross-fade, `uWaterBlend` stays 0) once its
    /// texture cache holds it; until then the analytic waves run.
    var normalMapId: UUID
    /// The displacer cuts for this prim's water (cycle 89,
    /// trunk `dedb0723`): the PRIMS/BOTH cuts whose Z range
    /// straddles this prim's level, largest first, packed into
    /// the water.mat slots by `MacWaterDisplacerSlots.pack`
    /// — the backend binds `count` / `rects` / `wakes` onto
    /// the instance's `uDisplacerCount` / `uDisplacerRect0..3` /
    /// `uDisplacerWake0..3`. Empty (count 0) when no displacer
    /// cuts this prim's water; the shader's count gate then
    /// reads no slot.
    var displacerSlots: MacWaterDisplacerSlots = .empty
    /// The shared atmosphere block, when the caller can supply it
    /// (BF-87-3); nil until the sky-sample feed lands.
    var atmosphere: MacWaterPrimAtmosphere?

    /// The analytic four-wave tables from the web renderer
    /// (`WATER_WAVES` in `sky.ts`) — the same constants the
    /// trunk sets on the region water instance; the analytic
    /// fallback path needs them. Bound once at creation.
    /// Pinned as the material-side contract in
    /// `MacWaterAnalyticFallbackContract` (cycle 97) — the
    /// vectors check the two copies are equal, so they
    /// cannot drift apart.
    static let waveFrequency: [Float] = [17.951958, 12.566371, 8.975979, 15.707963]
    static let wavePhase: [Float] = [1.73, 0.64, 1.27, 0.9]
    static let waveAmplitude: [Float] = [0.5, 0.5, 0.3, 0.4]
    static let waveDirection01: [Float] = [1, 0.3, 0.4, 0.75]
    static let waveDirection23: [Float] = [-0.5, 0.7, 0.63, -0.3]
    /// `uNormalScale` at creation (bound white until the fetch
    /// lands; the per-sync `normalScale` above takes over).
    static let waveNormalScale: Float = 0.06

    /// The cubemap mip-chain depth the probe-lod formula needs:
    /// `levels - 1 = 6` for the 64px/7-level cubemap (see
    /// `MacWaterGlint.swift`). No `DynamicCubemap` mirror exists
    /// in mac-seed yet, so the caller passes the depth its
    /// cubemap actually has; 7 is the trunk's
    /// `DynamicCubemap.levelsFor()` value.
    static let defaultCubemapLevels = 7

    /// The trunk's pixel-angle formula
    /// (`WorldRenderer.syncWaterPrims`): 60° vertical FOV over
    /// the viewport height (`coerceAtLeast(1)` — a zero height
    /// never divides by zero). The caller supplies the focused
    /// world view's height.
    static func pixelAngle(viewportHeight: Int) -> Float {
        Float((60.0 * .pi / 180.0) / Double(max(viewportHeight, 1)))
    }

    /// Compute the per-sync uniforms for `entry`. Returns nil
    /// when the entry's plan is not `.water`. `displacers` is
    /// the region's full displacer list (world space); this
    /// prim's water takes the ones whose Z range straddles its
    /// own level and whose `x` cuts prims — the region water
    /// takes its own selection in the session adapter
    /// (`regionDisplacerSlots(waterLevel:)`). Trunk
    /// `WaterPrimRenderer.updateUniforms` + `Materials.applyDisplacers`
    /// (cycle 89, `dedb0723`).
    static func make(
        entry: MacWaterPrimRendererEntry,
        light: MacEnvironmentLight,
        camera: SIMD3<Float>,
        timeSeconds: Float,
        pixelAngle: Float,
        cubemapLevels: Int = defaultCubemapLevels,
        atmosphere: MacWaterPrimAtmosphere? = nil,
        displacers: [MacWaterPrimRender.MacWaterDisplacerCutGeometry] = []
    ) -> MacWaterPrimUniforms? {
        guard let p = entry.params, let level = entry.waterLevel else { return nil }
        let ambient = light.sunUp ? light.sunAmbient : light.moonAmbient
        // Wind + time scale (format §3 S/W/O, cycle 94, trunk
        // `1e424b26`, `:core WaterPrimWind`): the description's
        // wave directions are prim-local (rotate with prim yaw);
        // the resolver turns them into world frame, rotates them
        // by the wind rotation O, and scales their scroll rate
        // by the wind speed W. The time scale S scales uTime, so
        // it moves every time-driven term in water.mat at once
        // (normal-map scroll, analytic phase, displacer wake).
        // With no keys the resolved values are today's values.
        let wind = MacWaterPrimWind.resolve(
            largeLocal: p.largeWaveDirection,
            smallLocal: p.smallWaveDirection,
            rotation: entry.rotation,
            windSpeed: p.windSpeed,
            windRotation: p.windRotation,
            timeScale: p.timeScale)
        let rough = MacWaterGlint.glintRoughness(Double(p.blurMultiplier))
        let spec = MacWaterGlint.waterSpecular(
            lightDiffuse: SIMD3<Double>(light.lightDiffuse),
            lightDirection: SIMD3<Double>(light.lightDirection))
        return MacWaterPrimUniforms(
            fogColor: p.colour,
            fogDensity: p.fogDensity,
            fresnelScale: p.fresnelScale,
            fresnelOffset: p.fresnelOffset,
            lightDirection: light.lightDirection,
            lightColor: light.lightDiffuse,
            surfaceAmbient: ambient,
            cameraPosition: camera,
            timeSeconds: MacWaterPrimWind.scaledTime(timeSeconds, timeScale: p.timeScale),
            pixelAngle: pixelAngle,
            waterHeight: level,
            waveDirection1: wind.largeDirection,
            waveDirection2: wind.smallDirection,
            turbulence: p.turbulence ?? 0,
            dynamicWaves: p.dynamicWaves == false ? 0 : 1,
            caustics: p.caustics ?? 0,
            refractionPlan: MacWaterRefractionContract.refractionPlan(
                for: p, eyeBelowWater: camera.z < level),
            normalScale: p.waveletNormalScale,
            roughness: Float(rough),
            reflectionLod: Float(MacWaterGlint.probeLod(roughness: rough, levels: cubemapLevels)),
            specular: SIMD3<Float>(Float(spec.x), Float(spec.y), Float(spec.z)),
            normalMapId: p.normalMapId,
            displacerSlots: MacWaterDisplacerSlots.pack(cuts: MacWaterPrimRender.cutsForLevel(
                displacers, waterLevel: level, want: .prims,
                max: MacWaterPrimRender.maxDisplacers)),
            atmosphere: atmosphere
        )
    }
}

// MARK: - Wall fog (prim's own water)

/// The water-fog uniforms for one water prim's walls: the
/// `Materials.applyPrimWaterFog` half of trunk `b8e4fb27`
/// (cycle 88). Unlike the surface uniforms (region EEP fog), a
/// prim's walls are fogged by the prim's OWN water — its face-0
/// colour, its clarity-derived density, its water level —
/// because the eye→fragment ray passes through that prim's
/// water. `fogKS` is `1 / max(lightDir.z, 0.3)`
/// (`llsettingsvo.cpp:1123`), the same formula
/// `MacWaterFog.waterFogKS` uses; the caller passes the live
/// light direction's value. The density is modified by the `u`
/// fog modifier while the eye is inside this prim's water
/// (`MacWaterFog.modifiedWaterFogDensity`, cycle 92, trunk
/// `84017d51`) — above water the raw density is returned
/// unchanged, so the above-water look is identical. The backend
/// binds these onto the wall entity's `prim_blend` material
/// instance alongside the live lighting (`applyLight`); the
/// values are plain data so the vectors can pin them without a
/// GPU.
struct MacWaterPrimWallFog: Equatable {
    /// Face-0 colour (the fog tint — format §2).
    var fogColor: MacWaterRgb
    var fogDensity: Float
    var fogKS: Float
    /// The plan's water level (`uWaterHeight`).
    var waterHeight: Float
    /// The driving camera position (`uEyePos`).
    var eyePosition: SIMD3<Float>

    /// Compute the wall fog for `entry`. Returns nil when the
    /// entry's plan is not `.water`.
    static func make(
        entry: MacWaterPrimRendererEntry,
        light: MacEnvironmentLight,
        camera: SIMD3<Float>
    ) -> MacWaterPrimWallFog? {
        guard let p = entry.params, let level = entry.waterLevel else { return nil }
        return MacWaterPrimWallFog(
            fogColor: p.colour,
            fogDensity: Float(MacWaterFog.modifiedWaterFogDensity(
                density: Double(p.fogDensity),
                fogMod: Double(p.fogModifier),
                underwater: entry.isUnderwaterEffect)),
            fogKS: Float(MacWaterFog.waterFogKS(lightDirZ: Double(light.lightDirection.z))),
            waterHeight: level,
            eyePosition: camera)
    }
}

// MARK: - Per-prim underwater params (cycle 92)

/// The nine `underwater.mat` uniforms for ONE water prim — the
/// `WaterPrimRenderer.updateUniforms` underwater half (cycle 92,
/// trunk `84017d51`). The value is `MacWaterUnderwaterParams`
/// (the region water's underwater value, `WaterUnderwater.swift`):
/// the same nine uniforms, with the prim's own fog — face-0
/// colour, clarity density modified by the `u` fog modifier
/// (`MacWaterFog.modifiedWaterFogDensity`, always the underwater
/// branch: this instance is only bound while the eye is inside)
/// — at the prim's level. The caller pushes these into the
/// prim's underwater material instance on EVERY sync, so the
/// swap never shows stale values (the trunk's rule); the swap
/// itself is `MacWaterPrimRenderer.syncUnderwater`, below.
/// The V volumetric lighting rides here too (cycle 111,
/// trunk `09a2beda`): `lightDirection` is the scene light's
/// sun direction and `volumetric` is the description's V
/// key (`feedValue(p.volumetricLighting)` — the macOS shape
/// of the trunk's `if (p.volumetricLighting == true) 1f else
/// 0f`), set beside it every sync so the shader's normalize
/// only ever runs on a real sun direction; absent means 0
/// means today's fog exactly. The region water never sets
/// either (its builder passes volumetric 0).
/// Returns nil when the entry's plan is not `.water`.
func macWaterPrimUnderwaterParams(
    entry: MacWaterPrimRendererEntry,
    light: MacEnvironmentLight,
    camera: SIMD3<Float>
) -> MacWaterUnderwaterParams? {
    guard let p = entry.params, let level = entry.waterLevel else { return nil }
    let ambient = light.sunUp ? light.sunAmbient : light.moonAmbient
    return MacWaterUnderwaterParams(
        fogColor: SIMD3<Float>(p.colour.r, p.colour.g, p.colour.b),
        density: Float(MacWaterFog.modifiedWaterFogDensity(
            density: Double(p.fogDensity),
            fogMod: Double(p.fogModifier),
            underwater: true)),
        ks: Float(MacWaterFog.waterFogKS(lightDirZ: Double(light.lightDirection.z))),
        waterHeight: level,
        cameraPos: camera,
        surfaceAmbient: ambient,
        lightColor: light.lightDiffuse,
        lightDirection: light.lightDirection,
        volumetric: MacWaterVolumetricContract.feedValue(p.volumetricLighting))
}

/// The per-sync refraction-plan feed (cycle 112, trunk
/// `d7fb4747`; consumed per sync since cycle 118, trunk
/// `11b5e5d2`): resolve the R/D/P plan for one marked prim
/// from its already-resolved params
/// (`MacResolvedWaterParams` — description over EEP, see
/// `MacWaterPrimRender.planFor`) and the eye side. The
/// caller supplies `eyeBelowWater` from the camera-vs-level
/// test — the same test as
/// `MacWaterPrimRender.isEyeInsideVolume` (camera below
/// the prim's water level means the eye looks through the
/// surface from below, so `b` is active). `MacWaterPrimUniforms.make`
/// calls this shape every sync (via
/// `MacWaterRefractionContract.refractionPlan`) and the
/// backend applies the plan to the sampled scene behind
/// the water; until the world view lands (O87-1) nothing
/// applies it and nothing on screen changes — the plan is
/// resolved per sync, consumed by the seam, exactly as the
/// trunk's `WaterPrimRefraction` is. Returns nil when the
/// entry's plan is not `.water`.
func macWaterPrimRefractionPlan(
    entry: MacWaterPrimRendererEntry,
    eyeBelowWater: Bool
) -> MacWaterRefractionPlan? {
    guard let p = entry.params else { return nil }
    return MacWaterRefractionContract.refractionPlan(for: p, eyeBelowWater: eyeBelowWater)
}

// MARK: - Displacer slots (slot packing, pure half)

/// The packed displacer-cut uniforms for one water.mat
/// instance: the pure half of the trunk's
/// `Materials.applyDisplacers` (cycle 89, `dedb0723`). The
/// caller passes the cuts already selected for this water's
/// level (`MacWaterPrimRender.cutsForLevel`) — the Z-range
/// straddle test is CPU-side, so the shader tests XY only.
/// The list is packed into the `maxDisplacers` slots in order;
/// missing slots are zeroed, and `count` gates every slot in
/// the shader, so a stale slot is never read. The backend
/// binds these onto the water material instance
/// (`uDisplacerCount`, `uDisplacerRect0..3`,
/// `uDisplacerWake0..3`) — the shell has no water.mat of its
/// own yet (no `.mat` file in mac-seed; the Filament material
/// arrives with the world view, O87-1), so the pack is data
/// until the backend applies it. The wake itself is the
/// description's `k` (0..10) per slot; the shader-side wake
/// shape — the trunk's 1 m band, slope up to 0.15 at k = 10,
/// fading to nothing at the band's outer edge — is a trunk
/// choice with no spec source (F89-3), pinned in
/// `docs/WATER-PRIMS-MACOS.md` for the backend to apply
/// verbatim when the material lands.
struct MacWaterDisplacerSlots: Equatable {
    /// How many slots carry a cut (`uDisplacerCount`).
    var count: Int
    /// One rect per slot (minX, minY, maxX, maxY); unused
    /// slots are [0, 0, 0, 0].
    var rects: [[Float]]
    /// One wake strength per slot; unused slots are 0.
    var wakes: [Float]

    /// No cuts: every slot zeroed, count 0.
    static let empty = MacWaterDisplacerSlots(
        count: 0,
        rects: Array(repeating: [0, 0, 0, 0], count: MacWaterPrimRender.maxDisplacers),
        wakes: Array(repeating: 0, count: MacWaterPrimRender.maxDisplacers))

    /// Pack `cuts` into the slots in order, first
    /// `maxDisplacers` only; missing slots are zeroed.
    /// Trunk `Materials.applyDisplacers` (cycle 89,
    /// `dedb0723`), verbatim apart from the material-instance
    /// bind, which is the backend's.
    static func pack(cuts: [MacWaterPrimRender.MacWaterDisplacerCutGeometry]) -> MacWaterDisplacerSlots {
        let n = min(cuts.count, MacWaterPrimRender.maxDisplacers)
        var rects: [[Float]] = []
        var wakes: [Float] = []
        for i in 0..<MacWaterPrimRender.maxDisplacers {
            if i < n {
                rects.append(cuts[i].rect)
                wakes.append(cuts[i].wakeStrength)
            } else {
                rects.append([0, 0, 0, 0])
                wakes.append(0)
            }
        }
        return MacWaterDisplacerSlots(count: n, rects: rects, wakes: wakes)
    }
}

// MARK: - Backend

/// The Filament side of the draw half, owned by the future world
/// view. The renderer class below calls these on the object-sync
/// cadence; the backend owns the entities, the vertex/index
/// buffers, the material instances, and the texture cache.
///
/// Normal-map gate (trunk `updateUniforms`, kept here as a
/// backend rule because the backend owns the texture cache):
/// bind the resolved map in both slots the first sync whose
/// cache holds it, flip `uUseNormalMap` to 1 then; a map that
/// has not landed yet keeps the analytic waves, and a map that
/// leaves the cache flips `uUseNormalMap` back to 0. The scroll
/// the material applies to the bound map is pinned in
/// `MacWaterPrimMaterialContract` (cycle 95, trunk `water.mat`
/// blob `293ad0ba`): `uWaveDir * t * coeff` with `t = uTime * 0.5`
/// (0.055 / 0.13 / 0.1) — the backend applies the contract
/// verbatim when the material lands; W and O never touch the
/// analytic fallback. The
/// reflections bind (cycle 91, trunk `0985e441`) rides
/// `applyEnvironmentMapBind` below: the backend binds the
/// resolved cubemap to `uEnvironmentMap` and flips
/// `uUseEnvironmentMap` to 1, or restores the white placeholder
/// and flips the flag back to 0 on the null bind — the analytic
/// `atmosphereColor` path resumes. Every entity is built with
/// culling off and no shadows (`castShadows(false)`,
/// `receiveShadows(false)`), exactly like the trunk.
protocol MacWaterPrimRendererBackend: AnyObject {
    /// Create one water entity for `entry` with `uniforms`
    /// applied, and return its backend handle. The entity is
    /// built on the water layer only (cycle 117, trunk
    /// `9ec76b87`): `.layerMask(WATER_LAYER_SELECT,
    /// WATER_LAYER_VALUES)` — select 0x03, values 0x02 — so
    /// the refraction pass (which deselects the water bit)
    /// never sees it in the behind-water target, while the
    /// main View (which opts into the water layer) still
    /// draws it. The mask is computed by
    /// `MacWaterRenderLayers.waterOnlyLayerMask` when the
    /// backend starts from an existing mask.
    func createWaterPrim(entry: MacWaterPrimRendererEntry, uniforms: MacWaterPrimUniforms) -> Int
    /// Rebuild the entity's geometry after the footprint moved
    /// (the trunk destroys + rebuilds the vertex/index buffers).
    func rebuildWaterPrimGeometry(handle: Int, geometry: MacWaterPrimRender.MacWaterPrimSurfaceGeometry)
    /// Apply the per-sync uniforms to the entity's material
    /// instance (unconditional per sync, like the region water).
    /// `uniforms.turbulence` goes onto `uTurbulence` here
    /// (cycle 96, trunk `20ed5243` — the material-side boost
    /// is pinned in `MacWaterTurbulenceContract`); the region
    /// water instance never gets it, and the underwater
    /// instance and the walls never consume it.
    /// `uniforms.dynamicWaves` goes onto `uDynamicWaves` here
    /// (cycle 105, trunk `e32ae6d3` — the material-side gate
    /// is pinned in `MacWaterDynamicWavesContract`); the region
    /// water instance sets it to 1 explicitly at creation, and
    /// the underwater instance and the walls never consume it.
    /// `uniforms.caustics` goes onto `uCaustics` here
    /// (cycle 109, trunk `73c9bdb6` — the material-side
    /// shimmer is pinned in `MacWaterCausticsContract`);
    /// the region water instance never gets it, and the
    /// underwater instance and the walls never consume it.
    /// `uniforms.refractionPlan` goes onto
    /// `uRefractionOffset` / `uRefractionEta` /
    /// `uRefractionDispersion` / `uRefractionDepth` here
    /// (cycle 118, trunk `11b5e5d2` — the material-side
    /// sample is pinned in `MacWaterPrimMaterialContract`);
    /// set unconditionally every sync like the other
    /// water uniforms — the shader only reads them while
    /// `uUseRefraction` is 1 (see `bindRefractionMap`
    /// below). The underwater instance and the walls
    /// never consume R/D/P.
    func applyWaterPrimUniforms(handle: Int, uniforms: MacWaterPrimUniforms)
    /// Remove the entity from the scene and destroy its entity,
    /// buffers, and BOTH material instances (the surface
    /// instance and the underwater instance, cycle 92).
    func destroyWaterPrim(handle: Int)

    /// Push the nine underwater uniforms into the prim's
    /// underwater material instance (cycle 92, trunk
    /// `84017d51`): the prim's own fog — face-0 colour,
    /// clarity density modified by the `u` fog modifier
    /// (always the underwater branch: this instance is only
    /// bound while the eye is inside) — at the prim's level,
    /// with the live camera / ambient / light colour. Called
    /// on EVERY sync so the swap never shows stale values.
    /// The V volumetric lighting rides here too (cycle 111,
    /// trunk `09a2beda` — the material side is pinned in
    /// `MacWaterVolumetricContract`): `params.lightDirection`
    /// goes onto `uLightDir` and `params.volumetric` onto
    /// `uVolumetric` every sync; the region water instance
    /// never gets either, and the surface instance and the
    /// walls never consume them.
    /// The material is `underwater.mat` (the region water's
    /// underwater variant, per prim); mac-seed holds no
    /// `.mat` / `.filamat` — the swap exists as the slot/pack
    /// contract + parity spec until the world view brings a
    /// material (O87-1), never faked as a live material.
    func applyWaterPrimUnderwater(handle: Int, params: MacWaterUnderwaterParams)
    /// Swap the prim's surface entity between its surface
    /// material instance and its underwater material instance
    /// (cycle 92, trunk `84017d51`): true binds the underwater
    /// variant, false binds the surface variant. Called only
    /// when the wanted state changes since the last sync —
    /// the region water's swap in `MacWaterUnderwaterMaterials`,
    /// per prim.
    func setWaterPrimUnderwater(handle: Int, underwater: Bool)

    /// Apply one resolved reflections-cubemap bind to the
    /// entity's water material instance (cycle 91, trunk
    /// `0985e441`): when `bind.texture` is non-nil the backend
    /// binds that cubemap (cast to its Filament Metal texture
    /// type) to `uEnvironmentMap`; when it is nil the backend
    /// restores the white placeholder cubemap. Either way it
    /// sets `uUseEnvironmentMap` to 1 when
    /// `bind.useEnvironmentMap` is true, 0 when false. Called
    /// only when `bind.changed` is true — the resolver's
    /// no-change verdict writes nothing.
    func applyEnvironmentMapBind(handle: Int, bind: MacEnvironmentMapBind<AnyObject>)

    /// Apply one refraction-texture bind to the entity's
    /// water material instance (cycle 118, trunk
    /// `11b5e5d2` — the trunk's
    /// `WaterPrimRenderer.applyRefractionMapBind`): when
    /// `texture` is non-nil the backend binds that
    /// texture (the RefractionPass colour texture, cast
    /// to its Filament Metal texture type) to
    /// `uRefractionMap` and sets `uUseRefraction` to 1;
    /// when it is nil the backend restores the white
    /// placeholder texture and sets `uUseRefraction` to
    /// 0, so the analytic refracted colour resumes. The
    /// texture is bound as sampler binding 4 in the
    /// trunk's recompiled water.filamat (matc 1.81, v81
    /// unlit); the macOS backend binds it onto the same
    /// `uRefractionMap` sampler when the material lands
    /// (O87-1). Called only when the texture identity
    /// moved — the renderer's identity gate, never per
    /// sync. The sampler is `MacRefractionSampler.
    /// clampLinear` (cycle 136, trunk `a3349b9a` —
    /// `Materials.clampLinearSampler`): linear / linear
    /// / clamp-to-edge, one mip level — never the
    /// repeating mipmap sampler, or refracted UVs near
    /// the viewport edges wrap to the opposite side.
    func applyRefractionMapBind(handle: Int, texture: AnyObject?, sampler: MacRefractionSampler = .clampLinear)

    /// Create one `prim_blend` wall entity for `entry` with
    /// `fog` applied, and return its backend handle. The walls
    /// reuse the plain-prim material, not water.mat — water.mat's
    /// vertex stage flattens z to `uWaterHeight`, so it cannot
    /// draw vertical faces — with the prim's face-0 colour and
    /// `wallAlpha` as the tint: the walls look like the prim's
    /// own side faces, which is what other viewers show for the
    /// same prim (format §2: the plain prim stays a fair
    /// stand-in). Built with culling off and no shadows, exactly
    /// like the surface entity. The wall entity is built on
    /// the water layer only too (cycle 117, trunk `9ec76b87`)
    /// — the same `.layerMask(WATER_LAYER_SELECT,
    /// WATER_LAYER_VALUES)` — so the walls never appear in the
    /// behind-water target either. Trunk
    /// `WaterPrimRenderer.createWall` (cycle 88, `b8e4fb27`).
    func createWallPrim(entry: MacWaterPrimRendererEntry, fog: MacWaterPrimWallFog) -> Int
    /// Rebuild the wall entity's geometry after the walls moved
    /// (the trunk destroys + rebuilds the vertex/index buffers).
    func rebuildWallPrimGeometry(handle: Int, walls: MacWaterPrimWallGeometry)
    /// Apply the per-sync wall fog to the wall entity's material
    /// instance (unconditional per sync, like the region water).
    func applyWallPrimFog(handle: Int, fog: MacWaterPrimWallFog)
    /// Remove the wall entity from the scene and destroy its
    /// entity, buffers, and material instance.
    func destroyWallPrim(handle: Int)
}

// MARK: - Reconcile

/// One drawn water prim, as the renderer class tracks it: the
/// backend handle and the footprint positions currently bound
/// (a geometry change rebuilds the buffers), plus the wall
/// entity's handle + bound wall positions when the plan is a
/// finite box with walls (cycle 88, `b8e4fb27`).
private struct MacWaterPrimDrawState {
    var handle: Int
    var positions: [Float]
    /// The wall entity's backend handle, when the prim has walls.
    var wallHandle: Int? = nil
    /// The wall positions currently bound (a geometry change
    /// rebuilds the wall buffers).
    var wallPositions: [Float] = []
    /// Whether the entity currently shows the underwater
    /// variant (cycle 92, trunk `84017d51` — the trunk's
    /// `PrimWater.underwater`).
    var underwater: Bool = false
}

/// The draw-half reconcile, mirroring the trunk's
/// `WaterPrimRenderer.sync` + `WorldRenderer.syncWaterPrims`
/// (cycle 87, `7e523fd1`). Runs on the object-sync cadence:
/// entries whose footprint is empty or over the 16-bit index
/// cap (65535 vertices) are skipped, stale prims are destroyed,
/// and the per-sync uniforms ride every sync so the waves keep
/// moving. The hidden set (`hiddenLocalIds(localIds:)`) is the
/// `WorldRenderer` hide: the prims' own faces take the
/// INVISIBLE_APPEARANCE path while their water entity draws —
/// the entity stays in the scene graph, so picking still hits
/// the prim. Displacers are collected by the caller into
/// `displacers` (the region's full cut list, world space) and
/// each prim water instance takes the PRIMS/BOTH cuts
/// straddling its own level (cycle 89, trunk `dedb0723`); the
/// region water takes its own selection through the session
/// adapter (`regionDisplacerSlots(waterLevel:)`). A displacer
/// prim's own faces stay drawn and it stays pickable — the
/// caller never puts a displacer id in the hide set.
/// Attachments never carry a marker, and sculpt prims never
/// reach this class — both are filtered by the caller, exactly
/// like the trunk's `syncWaterPrims` guards.
final class MacWaterPrimRenderer {
    private let backend: MacWaterPrimRendererBackend
    private var prims: [UUID: MacWaterPrimDrawState] = [:]

    /// Reflections cubemap currently bound to prim water's
    /// `uEnvironmentMap` (design §6, W-3; cycle 91, trunk
    /// `0985e441`): the same applied-id pattern as the region
    /// water's bind — the cubemap is rebuilt as a fresh texture
    /// object when the SH fingerprint moves, so an identity
    /// check is the rebind trigger. Nil while the analytic
    /// `atmosphereColor` path is in use. No separate enabled
    /// flag: the identity gate in
    /// [resolveEnvironmentMapBind] subsumes it — a null bind
    /// after a null bind is a no-change, never a re-set. The
    /// handle is opaque here (the backend casts it to its
    /// Filament Metal texture type); the resolver stays
    /// Filament-free.
    private var appliedEnvironmentMap: AnyObject? = nil

    /// Refraction texture currently bound to prim water's
    /// `uRefractionMap` (cycle 118, trunk `11b5e5d2`):
    /// the RefractionPass colour texture (the scene
    /// behind the water, water entities excluded). Same
    /// applied-id pattern as the cubemap bind: the pass
    /// rebuilds its target as a fresh Texture object on
    /// resize, so an identity check is the rebind
    /// trigger. Nil until the first resize — the water
    /// keeps the analytic refracted colour until then
    /// (`uUseRefraction` stays 0, so the texture is
    /// never read). The handle is opaque here (the
    /// backend casts it to its Filament Metal texture
    /// type).
    private var appliedRefractionMap: AnyObject? = nil

    /// The 16-bit index cap: the trunk's index buffer is USHORT,
    /// so a footprint over 65535 vertices is skipped, not drawn.
    static let maxFootprintVertices = 65535

    init(backend: MacWaterPrimRendererBackend) {
        self.backend = backend
    }

    /// Bind the reflections cubemap into every live prim-water
    /// instance (design §6, W-3; Killer Frost water prims, spec
    /// §3, Phase 5 track, step (c)+(d); cycle 91, trunk
    /// `0985e441`). The caller is the world view's environment
    /// sync, beside the region water's bind, so both water
    /// kinds always see the same cubemap: `texture` is the
    /// session's reflections cubemap (read from
    /// `MacWaterPrimSessionAdapter.currentEnvironmentMap`), or
    /// nil when the cubemap was torn down (dynamic-sky IBL flag
    /// off) or never built (format unsupported). A null bind
    /// restores the white placeholder and flips the flag back
    /// to 0, so the analytic path resumes. Rebinds only when
    /// the texture identity moves; a prim created after a bind
    /// starts in the bound state — see `sync`.
    func bindEnvironmentMap(_ texture: AnyObject?) {
        let bind = resolveEnvironmentMapBind(texture: texture, applied: appliedEnvironmentMap)
        if bind.changed {
            for state in prims.values {
                applyEnvironmentMapBind(handle: state.handle, bind: bind)
            }
        }
        appliedEnvironmentMap = texture
    }

    /// Apply one resolved cubemap bind to a single water
    /// material instance, through the backend that owns it.
    private func applyEnvironmentMapBind(handle: Int, bind: MacEnvironmentMapBind<AnyObject>) {
        backend.applyEnvironmentMapBind(handle: handle, bind: bind)
    }

    /// Bind the refraction texture into every live
    /// prim-water instance (cycle 118, trunk
    /// `11b5e5d2` — the trunk's
    /// `WaterPrimRenderer.bindRefractionMap`). The caller
    /// is the world view's environment sync, beside the
    /// region water's bind (`MacWaterPrimSessionAdapter.
    /// syncRefractionMaps`, the trunk's
    /// `WorldRenderer.syncEnvironment` hunk), so both
    /// water kinds always see the same texture:
    /// `texture` is the world view's `MacRefractionPass`
    /// colour texture, or nil before the first resize. A
    /// null bind leaves the analytic path in place (the
    /// flag stays 0, so the texture is never read).
    /// Rebinds only when the texture identity moves; a
    /// prim created after a bind starts in the bound
    /// state — see `sync`. The stereo frame loop binds
    /// per eye through the same method
    /// (`MacWaterPrimSessionAdapter.
    /// bindStereoEyeRefractionMap`, cycle 119) — the same
    /// two binds, one eye's texture at a time. Every
    /// bind uses `MacRefractionSampler.clampLinear`
    /// (cycle 136, trunk `a3349b9a`): linear / linear /
    /// clamp-to-edge, one mip level — never the
    /// repeating mipmap sampler.
    func bindRefractionMap(_ texture: AnyObject?) {
        if texture === appliedRefractionMap { return }
        for state in prims.values {
            applyRefractionMapBind(handle: state.handle, texture: texture)
        }
        appliedRefractionMap = texture
    }

    /// Apply one refraction bind to a single water
    /// material instance, through the backend that owns
    /// it.
    private func applyRefractionMapBind(handle: Int, texture: AnyObject?) {
        backend.applyRefractionMapBind(handle: handle, texture: texture, sampler: .clampLinear)
    }

    /// Number of marked water prims currently drawn — the trunk's
    /// `WorldStats.waterPrims` (`waterHiddenLocalIds.size`).
    var waterPrimCount: Int { prims.count }

    /// Number of drawn wall sets — one per drawn finite-box prim.
    var wallPrimCount: Int { prims.values.filter { $0.wallHandle != nil }.count }

    /// Number of drawn prims currently showing the underwater
    /// variant (cycle 92, trunk `84017d51`).
    var underwaterPrimCount: Int { prims.values.filter { $0.underwater }.count }

    /// The object ids currently drawn.
    var drawnObjectIds: Set<UUID> { Set(prims.keys) }

    /// The local ids whose faces are hidden because their water
    /// is drawn. `localIds` maps object id → local id (Int64,
    /// the shell's local-id type — see `FilamentLights`); ids
    /// with no local id are not hidden.
    func hiddenLocalIds(localIds: [UUID: Int64]) -> Set<Int64> {
        Set(prims.keys.compactMap { localIds[$0] })
    }

    /// Reconcile the drawn water prims with `entries` and push
    /// the per-sync uniforms. `light` is the scene light, `camera`
    /// the driving (focused world view) camera position,
    /// `timeSeconds` the frame clock, `pixelAngle` the trunk's
    /// 60°-over-height formula (`MacWaterPrimUniforms.pixelAngle`),
    /// `cubemapLevels` the reflection cubemap depth (default 7).
    /// `displacers` is the region's full displacer list (world
    /// space); each prim water instance takes the PRIMS/BOTH
    /// cuts straddling its own level (cycle 89, trunk
    /// `dedb0723`) — set unconditionally every sync like the
    /// other water uniforms, so a displacer that moves or
    /// leaves takes effect on the next sync.
    func sync(
        entries: [MacWaterPrimRendererEntry],
        light: MacEnvironmentLight,
        camera: SIMD3<Float>,
        timeSeconds: Float,
        pixelAngle: Float,
        cubemapLevels: Int = MacWaterPrimUniforms.defaultCubemapLevels,
        atmosphere: MacWaterPrimAtmosphere? = nil,
        displacers: [MacWaterPrimRender.MacWaterDisplacerCutGeometry] = []
    ) {
        var keep: Set<UUID> = []
        for entry in entries {
            guard let id = entry.objectId else { continue }
            guard entry.geometry.indexCount > 0,
                  entry.geometry.indexCount <= Self.maxFootprintVertices else { continue }
            guard let uniforms = MacWaterPrimUniforms.make(
                entry: entry, light: light, camera: camera,
                timeSeconds: timeSeconds, pixelAngle: pixelAngle,
                cubemapLevels: cubemapLevels, atmosphere: atmosphere,
                displacers: displacers) else { continue }
            keep.insert(id)
            if var state = prims[id] {
                if entry.geometry.positions != state.positions {
                    backend.rebuildWaterPrimGeometry(handle: state.handle, geometry: entry.geometry)
                    state.positions = entry.geometry.positions
                    prims[id] = state
                }
                backend.applyWaterPrimUniforms(handle: state.handle, uniforms: uniforms)
            } else {
                let handle = backend.createWaterPrim(entry: entry, uniforms: uniforms)
                prims[id] = MacWaterPrimDrawState(handle: handle, positions: entry.geometry.positions)
                // Reflection env: white placeholder + analytic
                // atmosphereColor until the cubemap binds — unless
                // it already has: a prim created after the cubemap
                // landed resolves against the current applied state
                // and starts in the bound state, so it never shows
                // the analytic path until a rebind that may never
                // come (cycle 91, trunk `0985e441`). The trunk
                // applies this inside `create`, before building
                // buffers; here the backend applies the uniforms
                // at creation and the bind lands immediately
                // after, in the same sync iteration — the same
                // resulting instance state, no frame in between.
                let initialEnvBind = resolveEnvironmentMapBind(
                    texture: appliedEnvironmentMap, applied: nil)
                if initialEnvBind.changed {
                    applyEnvironmentMapBind(handle: handle, bind: initialEnvBind)
                }
                // Refraction texture: a prim created after
                // the pass produced its first texture starts
                // in the bound state; before that the white
                // placeholder + flag 0 keep the analytic path.
                // See bindRefractionMap() for the bind policy
                // (cycle 118, trunk `11b5e5d2`).
                applyRefractionMapBind(handle: handle, texture: appliedRefractionMap)
            }
            syncUnderwater(id: id, entry: entry, light: light, camera: camera)
            syncWall(id: id, entry: entry, light: light, camera: camera)
        }
        for id in prims.keys where !keep.contains(id) {
            if let state = prims.removeValue(forKey: id) {
                if let wallHandle = state.wallHandle {
                    backend.destroyWallPrim(handle: wallHandle)
                }
                backend.destroyWaterPrim(handle: state.handle)
            }
        }
    }

    /// Push the per-prim underwater uniforms + swap the
    /// prim's surface to the underwater variant while the eye
    /// is inside its water (cycle 92, trunk `84017d51`): the
    /// underwater params ride EVERY sync with the prim's fog —
    /// face-0 colour, clarity density modified by the `u` fog
    /// modifier (always the underwater branch) — at the prim's
    /// level, so the swap never shows stale values; the entity
    /// swaps material instances only when the eye crosses
    /// into/out of the prim's water — the region water's swap
    /// in `MacWaterUnderwaterMaterials`, per prim. The wanted
    /// state is `entry.isUnderwaterEffect`: the plan-time
    /// eye-inside flag, unless the description sets `U0`.
    private func syncUnderwater(
        id: UUID,
        entry: MacWaterPrimRendererEntry,
        light: MacEnvironmentLight,
        camera: SIMD3<Float>
    ) {
        guard var state = prims[id] else { return }
        guard let params = macWaterPrimUnderwaterParams(entry: entry, light: light, camera: camera)
        else { return }
        backend.applyWaterPrimUnderwater(handle: state.handle, params: params)
        let wantUnderwater = entry.isUnderwaterEffect
        if wantUnderwater != state.underwater {
            backend.setWaterPrimUnderwater(handle: state.handle, underwater: wantUnderwater)
            state.underwater = wantUnderwater
            prims[id] = state
        }
    }

    /// Reconcile the finite-box walls for one prim: create the
    /// wall entity on the first sync that carries walls, rebuild
    /// it when the wall geometry moves, and destroy it when the
    /// plan stops being a finite box (or the geometry empties).
    /// A wall entity is never created for a plan without walls.
    /// Trunk `WaterPrimRenderer.syncWall` (cycle 88, `b8e4fb27`).
    /// Called on the same object-sync cadence as `sync`, after
    /// the surface uniforms — so the wall fog rides the live
    /// lighting every sync, like the trunk's `updateWallUniforms`.
    private func syncWall(
        id: UUID,
        entry: MacWaterPrimRendererEntry,
        light: MacEnvironmentLight,
        camera: SIMD3<Float>
    ) {
        guard var state = prims[id] else { return }
        let walls = entry.walls
        if walls.indexCount == 0 || walls.indexCount > Self.maxFootprintVertices {
            if let wallHandle = state.wallHandle {
                backend.destroyWallPrim(handle: wallHandle)
                state.wallHandle = nil
                state.wallPositions = []
                prims[id] = state
            }
            return
        }
        guard let fog = MacWaterPrimWallFog.make(entry: entry, light: light, camera: camera) else { return }
        if let wallHandle = state.wallHandle {
            if walls.positions != state.wallPositions {
                backend.rebuildWallPrimGeometry(handle: wallHandle, walls: walls)
                state.wallPositions = walls.positions
                prims[id] = state
            }
            backend.applyWallPrimFog(handle: wallHandle, fog: fog)
        } else {
            let wallHandle = backend.createWallPrim(entry: entry, fog: fog)
            state.wallHandle = wallHandle
            state.wallPositions = walls.positions
            prims[id] = state
            // The trunk's `createWall` applies the wall uniforms
            // at creation AND `syncWall` applies them again at
            // the end of the sync; the backend's `createWallPrim`
            // applies `fog` at creation, and this re-apply keeps
            // the same sequence.
            backend.applyWallPrimFog(handle: wallHandle, fog: fog)
        }
    }

    /// Destroy every drawn water prim (renderer teardown —
    /// the trunk's `WaterPrimRenderer.destroy`, called from
    /// `WorldRenderer.destroy`).
    func destroy() {
        for state in prims.values {
            if let wallHandle = state.wallHandle {
                backend.destroyWallPrim(handle: wallHandle)
            }
            backend.destroyWaterPrim(handle: state.handle)
        }
        prims.removeAll()
    }
}

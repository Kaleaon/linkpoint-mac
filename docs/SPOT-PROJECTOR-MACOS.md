# Spot projector pass — macOS

**Mirror cycle 29, 2026-12-01.** Target: the projection-texture
projector pass (design §6, E-3 remainder), LANDED in
Linkpoint-Android remote main `5831c426` (local `d4b2c77`, tree
`99e6ffba`; sessions 244/245, COMPLETE ~06:45 CST). Capture note:
`~/workspace/goals/linkpoint-viewer-new-version-continual-development/hidden_files/spot-projector-s244.md`.

## What the Android chunk is

`SpotProjector.kt` — a pure resolver over `FilamentLightSpec` +
`LightImageParams` + prim scale + fetched texture width, in basis
form (origin + orthonormal basis right/up/axis + tan(fov/2) +
aspect + near/far/range + focus/ambiance/projLod + linear colour ×
alpha + falloff + size), NOT the viewer's 4×4 `proj_mat`;
`projectToTc` mirrors `clipProjectedLightVars` in world space;
`l_dist` for the focus ramp is `dot(pos − center, axis)` with
center = light position, NOT the projector origin; the half-vector
light direction uses the ORIGIN; distance attenuation uses
center-based dist. `FilamentLightSpec` gains `colorA` (colour
alpha = intensity) and `lightFalloff` (stored falloff × 0.5, the
deferred shader uniform). `WorldRenderer.syncLights` prefetches
each textured spot's projection texture via `gpuTextures.get`
(residency only; null while downloading/failed, retries next
sync). `SpotProjectorTest` 19/19 (hand-computed vectors).

## macOS mapping

| Android (Kotlin) | macOS (Swift) | Notes |
|---|---|---|
| `SpotProjector` | `MacSpotProjector` (`Linkpoint/SpotProjector.swift`) | Field for field; `Vec3` → `SIMD3<Float>`, `Quat` → `simd_quatf` |
| `ProjectedTc` | `MacProjectedTc` | Same |
| `projectorOrigin` | `macProjectorOrigin` | `simd_act` is the rotation application |
| `projectorRange` | `macProjectorRange` | Same |
| `projectToTc` | `macProjectToTc` | Same |
| `insideCone` | `macInsideCone` | Same |
| `focusLodFor` | `macFocusLodFor` | Same |
| `diffuseEdgeFade` | `macDiffuseEdgeFade` | Same |
| `ambientRadialFalloff` | `macAmbientRadialFalloff` | Same |
| `projectorLod` | `macProjectorLod` | Same |
| `resolveSpotProjector` | `macResolveSpotProjector` | Same null rules |
| `ProjectorCandidate` | `MacProjectorCandidate` | Same |
| `selectBoundProjector` | `macSelectBoundProjector` | Same |
| `FilamentLightSpec.colorA` | `MacFilamentLightSpec.colorA` (`FilamentLights.swift`) | `= p.intensity` at resolve |
| `FilamentLightSpec.lightFalloff` | `MacFilamentLightSpec.lightFalloff` | `= p.falloff * macDeferredLightFalloff` at resolve |
| `syncLights` prefetch loop | `macPrefetchProjectorTextures(specs:source:)` | Residency only; see below |
| `gpuTextures.get` | `MacProjectionTextureSource` protocol | Width source; see below |
| — | `PunctualLightSessionAdapter.spotProjectorCandidates(specs:scales:)` | Adapter seam; see below |

Guards (deliberate trunk deviations, all mirrored): fov/2
coerced into the Filament cone range, half-angle capped just
below π/2 (`macProjectorHalfFovMaxRad = macSpotConeMaxRad −
1e-3`), scale components coerced to ≥1e-6, range clamped to
≥1e-3, `diffuseEdgeFade` with projLod ≤ 0 / edge ≤ 0 returns
1.0.

## Prefetch seam (residency only)

`MacProjectionTextureSource` (in `SpotProjector.swift`) is the
world view's side of the prefetch:
`projectionTextureWidth(for:)` returns the fetched width when
the texture is resident, nil while downloading / decoding /
failed — the caller retries on the next sync (the same
no-back-off policy as the other binds). `noteProjectorTextureUsed`
marks a resident projector texture used this frame (eviction
protection — the `GpuTextureCache.noteUsed` half of Android
`GpuTextures.get`); it defaults to a no-op for sources that
track residency elsewhere.

`macPrefetchProjectorTextures(specs:source:)` mirrors the
Android `syncLights` loop: one pass over the frame's specs,
records the resident widths, marks each used. The returned map
is what `macSelectBoundProjector` reads for `PROJECTOR_LOD`, so
the bound-projector resolve costs no second fetch. Per-frame
flow for the world view, once it lands: specs →
`macPrefetchProjectorTextures` → `spotProjectorCandidates` →
`macSelectBoundProjector(candidates:textureWidth:)` with the
prefetch map.

OPEN FLAG (from the Android capture note): `projLod` needs the
fetched texture width, and the fetcher releases decoded pixels
after upload — so the world-view implementation must REMEMBER
the width alongside the uploaded Filament texture (in
`GpuTextureCache` or beside it). Until that half lands, the
source answers nil for every id and no projector binds — the
resolver never invents a width.

## Adapter seam

`PunctualLightSessionAdapter.spotProjectorCandidates(specs:scales:)`
builds the candidates from the frame's specs + the last frame's
faded set (image + rotation) + a caller-supplied `scales` map.
Call it AFTER `filamentLightSpecsAndShadowWinners` in the same
frame, so no extra fader tick runs. A spec yields NO candidate
when it has no faded entry, no projection image, or no scale
entry — recorded, never defaulted: a guessed scale would
silently distort the frustum.

Prim scale is NOT in the feed yet (`MacSceneLightObject`
carries no scale — the base E-3 export has no `worldTransform`
half). The feed shim supplies the `scales` map; the base export
is the open item (same open item as the adapter's rotation
note).

## NOT built this cycle (honest limits)

- The material-side `postLighting` term is NOT landed —
  Android session 246 is IN FLIGHT on it. This cycle is the
  resolver + the prefetch/selection seam only; no material
  carries a projector term yet, and the Filament spot entity
  for a textured spot is NOT suppressed (suppressing without
  the term would make textured spots dark; keeping the entity
  AND adding the term later would double-count — the material
  chunk owns both halves together).
- Texture V orientation unconfirmed on screen (same caveat as
  the moon texture, s214). On-screen look unverified (no
  device). Live OpenSim proof unattempted.
- `projLod` width-remembering half: open flag above.

## FLAG: struck line pins

From the s244 capture note: the s238/s241 `pipeline.cpp` /
`llvovolume.cpp` line pins are STRUCK pending a re-pinning pass
— do NOT cite them. The shader pins (`spotLightF`,
`pointLightF`, `deferredUtil`) and the `llprimitive.cpp` pins
are raw-verified session 244. The formulas and content stand
(corroborated across captures and by the raw shader reads).

## Verification

- Test vectors:
  `~/workspace/goals/linkpoint-viewer-for-apple-platforms-continual-development/hidden_files/test-vectors/cycle29-macos-spot-projector-vectors.py`
  — the 19 Android `SpotProjectorTest` vectors transliterated
  (same hand-computed numbers, same deltas) + macOS
  colorA/lightFalloff, prefetch, bound-selection, and
  adapter-skip checks + source pins + OpenSim liveness.
  **51/51 PASS** (first run 49/51 — two harness-string fixes,
  the Swift was right in both cases). Remote main `e37c79b1`,
  tree `1492c390` verified after the push.
- Balance + pbxproj:
  `.../test-vectors/cycle29-macos-check.py` (copy of the
  cycle-28 check, re-run) — proper mode-stack scanner over all
  Swift files, 0 errors; pbxproj referentially validated (all
  ids unique — the cycle-16 duplicate-id class stays absent —
  0 dangling, all files have Sources entries).
- No Xcode compile here — Apple proof pending. First Xcode
  build must confirm: the `LinkpointBase` module name, the
  `simd_act` / `simd_quatf` spellings as used here, the
  width-remembering store against the real Filament texture
  type, and that `SpotProjector.swift` builds in the target.
  Apple-side status UNVERIFIED-ON-APPLE.

## Notes

- No iOS code. No base-seed, design, or Linkpoint-Apple writes.
  No WORK-QUEUE claim. No §12 open item decided.
- Disk: 54 GB free at start (BELOW the 55 GB floor; no
  downloads — source-only work).
- Catch-up: none for macOS this cycle — the projector piece is
  landed. Next mirror target: whatever cycle 30 picks (the
  material-side `postLighting` term, once Android session 246
  lands it — do NOT build it from the s244 capture note alone).

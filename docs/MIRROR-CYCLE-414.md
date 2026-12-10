# Mirror cycle 414 (macOS) — sky world vertex domain

Target: Android `96331384`
(`96331384cc0617617a6f7446fd00bb86f71b55bb`, parent
`fe51689d`, "refactor(materials): switch sky elements to
world vertex domain", 34 files). This leg mirrors the
sky/materials + render-policy contract half as a macOS
translation. The rest of that commit (CameraRig coupling,
login/wire/session, WorldScreen/UI, particles/terrain/
water renderer internals, screenshot) is outside this
bounded chunk and is NOT claimed here.

Remote macOS head at cycle start:
`01e76067e9e9e531a708a15828598ec4a4a11443`, tree
`265322ca28eb52d4f9a56bcebded069eeee47d61` (fresh
`heads.py` read); local mac-seed HEAD tree identical —
sync gate passed before editing.

## Android source (verified this cycle)

- Commit read via the fixed `gh_commit.py`: 34 files,
  message/parent match the brief.
- `FilamentRenderPolicy.kt` at `96331384` (blob fetch):
  priority hierarchy `PRIORITY_SKY` 0,
  `PRIORITY_STARS_AND_AURORA` 1, `PRIORITY_CLOUDS` 2,
  `PRIORITY_OPAQUE_WORLD` 4, `PRIORITY_WATER` 5,
  `PRIORITY_TRANSPARENT_AND_PARTICLES` 6,
  `PRIORITY_GOD_RAYS` 7; dome radii sky 1060 m,
  stars/aurora 1050 m, clouds 1040 m, god rays 1030 m
  (all < `CAMERA_FAR` 1100 m, > 512 m max draw).
- Materials (blob fetch): `aurora_sky.mat`,
  `clouds.mat`, `god_rays.mat`, `stars.mat` switch
  `vertexDomain: device` → `world`, `depthCulling: true`,
  `depthWrite: false`, vertex shaders centre the dome on
  the camera (`getWorldCameraPosition() + p * radius`);
  new `sky.mat` (opaque, world, 1060 m), `water.mat` /
  `underwater.mat` (transparent, no `vertexDomain` line =
  Filament world default, world-space surface positions).
- `EnvironmentRenderer.kt` at `96331384`: sky/clouds/
  aurora/god-rays are unit icosphere(2) domes (god rays
  no longer a fullscreen quad; UV0 filled 0.5), stars are
  dome billboard quads; all bounding box ±1e6, culling
  off, no shadows, priorities from the policy constants;
  water priority 5 with the water layer mask.

## What landed (macOS, this cycle)

- `Linkpoint/MacFilamentRenderPolicy.swift` — priority
  constants 0/1/2/4/5/6/7 and dome radii
  1060/1050/1040/1030 (superseding cycle 369's single
  1050 m `skyDomeRadiusMeters`, now the sky layer's
  1060 m); new `MacSkyLayerContract` +
  `MacSkyMaterialContract` pinning all five sky layers
  (name, blending, `vertexDomain: world`,
  `depthWrite: false`, `depthCulling: true`, priority,
  radius) plus the new `water`/`underwater` names at
  priority 5. Translation note: macOS has no live
  Filament world view yet, so — as in cycle 369 — the
  contract is pinned data the Metal backend must satisfy,
  not a claim of a running renderer.
- `Linkpoint/AuroraPass.swift` —
  `MacAuroraMaterialContract` updated from the stale
  device-domain/no-depth-culling description to the
  96331384 contract: world domain, depth culling on,
  radii from the policy, god-rays geometry now
  icosphere(2) dome instead of the fullscreen quad.
- `Linkpoint/MacFilamentRenderPolicyTestVectors.swift`
  — V7 `checkSkyWorldVertexDomain()` added to
  `checkAll()`: priority sequence, nested radii inside
  512..<1100, every layer world-domain/depth-culled/no
  depth write, blending pins, aurora/god-rays contract
  agreement.
- This doc. No new Swift files, so no pbxproj change —
  the known pre-existing duplicate fileRef defect is
  untouched and not worsened.

## Verification

- Landed on remote mac main as
  `b6c9e16aaf6d6ba48ed58933d5537de68caea536`
  (parent `01e76067`, tree
  `f6a64b497b8cf1570d9136fc7470ab3021f12b0d` = local
  tree; 4 files read back via `gh_commit.py`). This
  record-fill commit follows it.
- Swift balance via the fixed `vectors.py`
  `swift_balance`, imported and called directly
  (vectors.py ignores argv): 0 errors on all three
  touched Swift files.
- V7 goldens recomputed in Python from the pinned
  constants (priorities, radii nesting/bounds): pass.
- Apple proof pending — no Xcode compile on this VM;
  Filament-on-Metal consumption waits on the world view
  (same honest gap as cycle 369 O369-1/O369-4).

## Remains (not this chunk)

- CameraRig coupling, login/wire/session, WorldScreen/
  UI, particles/terrain/water-renderer internals from
  96331384 — separate mirror chunks.
- Live `.mat` compilation / world-view wiring on macOS.
- The refraction-gating / CSM / sync-throttle / particle
  policy additions in the same `FilamentRenderPolicy.kt`
  (+198 lines) — not sky-domain; queued as their own
  chunk rather than folded in here.

# Mirror cycle 429 (macOS) — GPU skinning alpha/BoM/fullbright/Bento

Target: Android PR73 `bc125f746fff99584c5265a09986681705402681`
(19 files, +1591/-162), read exactly from the pinned commit.
Disk 67 GB free. Base untouched (AvatarRig +109 is a
base-candidate; U-67 in flight). GLES leg Android-only —
intent translated, no GLES code here.

## Contract (exact, Android PR73)

- Eligibility (`WorldRenderOptimization.faceRequiresCpuSkinning`):
  with `prim_lit_skinned` + new `prim_lit_skinned_mask` +
  `prim_unlit_skinned`, opaque/hidden/BoM/alpha-cutout/
  alpha-blended/PBR MASK+BLEND/fullbright rigged faces all
  stay GPU-skinned. CPU fallback only when the needed
  variant is unavailable: hidden (IMG_INVISIBLE, alpha
  <=0.01 unless PBR opaque, fully-transparent non-BoM) ->
  masked; BoM alpha<0.99 (non-PBR-opaque) -> unlit, BoM
  texture-alpha not fully transparent -> masked; fullbright
  -> unlit; MASK glow>0 -> unlit else masked; BLEND ->
  unlit; OPAQUE alpha<0.99 or texture-alpha -> unlit.
- Materials: `prim_lit_skinned_mask` lit/masked,
  maskThreshold 0.5, object vertexDomain, requires
  uv0/tangents/boneIndices/boneWeights, full PBR param set;
  BoM cutoff 0.5, hidden cutoff 1.0. `prim_unlit_skinned`
  unlit/transparent, depthWrite false, worldNrm, uColor/
  uLight*/uAmbient/uGlow/uUseTexture/uFullbright/uUvXform/
  uRotation/uTexture; counts as blend face.
- Cache keys: `LitSkinnedMaterialKey` gains masked+cutoff
  (ofMasked); new `UnlitSkinnedMaterialKey` (color, glow,
  fullbright, texture, repeat/offset/rotation, doubleSided).
  `SharedGeometryKey.RiggedMesh` gains maxBonesLimit=255.
- Bone cap 1...255; core `compactFaceJoints` remaps a
  face's weighted joints (weight>1e-6, in-range) into a
  0..<N palette, nil over cap/unrigged/short arrays, empty
  -> [0]; `flattenCompactedPalette` gathers count*16
  column-major floats. Bento faces under cap GPU-skin even
  when the whole skeleton exceeds it.
- VB churn: two persistent direct buffers alternated per
  dynamic update (async upload never races next CPU write),
  zero steady-state allocation, grow-only.

## Landed (macOS translation)

- `Linkpoint/GraphicsQualitySettings.swift` (in project, no
  pbxproj change; duplicate fileRef ...12E untouched):
  exact `shouldHideTransparentFace` + new
  `faceRequiresCpuSkinning` replacing the opaque-only rule,
  `MacSkinnedMaterialVariant` (names/thresholds/cutoffs),
  `MacLitSkinnedMaterialKey`/`MacUnlitSkinnedMaterialKey`,
  17 pinned vectors.
- `Linkpoint/MacSharedRenderResourcePool.swift`:
  `riggedMesh` key + maxBonesLimit=255,
  `macCompactFaceJoints`/`macFlattenCompactedPalette` on
  `MacMeshFace`, `MacDynamicVertexBufferPair` (Data slabs,
  Metal parameters), 8 pinned vectors.
- Contract/policy only: no avatar draw surface consumes
  this yet on macOS and the .mat pair is not compiled for
  Metal here — stated, not faked.

## Verification

- swift_balance ([],0) on both files (vectors.py import).
- Eligibility cross-checked in a Python mirror (11/11).
- No Xcode/matc — Apple proof pending, UNVERIFIED-ON-APPLE.

## Catch-up

- Compile prim_lit_skinned_mask/prim_unlit_skinned for
  Metal, wire variant selection + compaction + VB pair
  into the avatar draw path when it lands; retire the
  shell compaction copy when base lands AvatarRig (U-67).

Landed: remote `6dce8f47b179a5f43853b3bf1d8be11ffe37a39a`
(parent `4657609e`, tree
`ea51a9efeda7421de508029ba42c5b8d51c34c15` == local tree),
verified by fresh branch readback.

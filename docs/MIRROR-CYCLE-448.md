# Mirror cycle 448 (macOS) — 5959400e sub-chunk D residual

Target: Android `5959400e1f409846bf418f3b11eb1c38b9743f84`
sub-chunk D RESIDUAL only: Models.kt WornWearable +
TeleportHistoryState.recentLocations ONLY (TeleportHistory
entry/filter + InventoryState link resolution credited 447),
Hud.kt, LlMesh.kt, SceneStore.kt, WorldPicker.kt,
WorldRenderer.kt + GlesWorldRenderer.kt twins (landed once),
HudRenderer.kt, GlesShaderLibrary.kt skinning. Extracted via
PAT patch vs parent. Sub-chunks A/B/C (445/446/447) credited.

## Landed
- `MacScenePickPolicy.swift`: Models residual (WornWearable
  triple identity — MacWornWearable already carries it,
  cycles 420-423; recentLocations default); Hud pick (signed
  1e-4 scale clamp, bounds-checked mesh ray-triangle,
  barycentric UV with bu/bv clamp fallback, depth =
  hudPos.x - origin.x); LlMesh (alt_inverse_bind_matrix
  mapNotNull + size==names, zero-position LOD skip, whole-
  triangle u16 validation, u16 normals /65535*2-1 renormalized
  with +Z fallback); SceneStore (visited-set subtree collect
  + descendant removal traversal, depth cap as Android);
  WorldPicker (avatar halfExtents height clamp 0.6...4.0,
  rigged envelope 1.5/1.5/1.8, rigid pad 0.65 vs 0.5 at 1e-4
  shear/radiusOffset floored 0.025, rigged triScale 1,1,1,
  transform-provider Elvis chain); renderer twins once
  (isRiggedMeshObject, pickTransform HUD/rigged/bone
  decisions, CPU skin pick faces + pose height clamp
  0.5...3, mediaTextureIds by faceIndex, prim_blend priority
  recomputed over applied faces, FACE_TO_BAKED_SLOT by
  faceIndex with UPPER_BAKED fallback, GLES gpuSkinning
  signature term); HudRenderer (incomplete only when asset
  not permanently failed, appearances sized/clamped by
  faceIndex); skinning weights (wSum normalize, <=1e-5
  identity) + MSL equivalent for Filament-Metal.
- `MacScenePickPolicyTestVectors.swift`: 99 pure checks.
  pbxproj IDs ...190/...191 unique (...12E untouched).
- Live-wired: `MacTeleportHistoryState.recentLocations`
  added, preserved by every Back/Forward transition.
  Scene/mesh/HUD renderer surfaces do not exist in the mac
  shell yet (base U-67) — contract + vectors, honestly
  labelled; nothing auto-starts. macOS translation: mouse +
  keyboard picking per window, Metal skinning, no Android/
  iOS shell code copied.

## Verification
- swift_balance ([],0) x3 via vectors.py import.
- Python mirror of HUD ray-triangle (t=2, bu=0.25, bv=0.5),
  signed clamp, normal decode PASS.
- Apple proof pending — no Xcode compile on this VM.

## Catch-up
- G-448-1: live scene renderer / mesh decoder / HUD overlay
  wiring when base surfaces land (U-67).
- G-448-2: Xcode/device proof, XCTest target for vectors.
- G-448-3: sub-chunk E tests in a later cycle.

Remote: 00f19dc425c9bec95f69804440beb4126aa38e8e, tree e0675f222e36323eab7ce20502e1f6c658d7ee2f (verified equal local/remote, parent 83e5eeca).

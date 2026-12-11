# Mirror cycle 454 (macOS) — pose/rigged-skinning unify

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. No live Metal world view yet: contract
live-wired into the existing pose coordinator, renderer
consumption pending.

## Target

Android PR #112 merge `ea17f1bc7adc0f76b8274e2ca9ba13510a8869eb`
(5 files +412/-630, read exactly via PAT): Filament
`AvatarRenderer` stops duplicating pose state and delegates to
`SharedAvatarPoseCoordinator` (already the GLES backend's);
`selfPoserOverrides` moves into the shared coordinator
(changed map dirties all avatar states, same map no-op, applied
self-only on create + update paths); GLES `avatarPoseState`
setter forwards `AvatarPoser.toQuaternionMap(value)`; indexed
update pose-tracks only mesh-sculpt Animesh; unified
`buildRiggedOrStaticMeshDrawn` (rigged iff skin + any rigged
face, else static fallback; progressive priority self-or-
distance strict `<`; GPU bone count else 0), unified
`reskinRiggedIfNeeded(owner, isAnimesh)` (missing-state skip,
JellyDolled-owner skip, revision-change only) and
distance-gated dispatch (GPU/CPU squared limits, inclusive).
Three `FilamentSharedCoreTest` additions pin it.

## macOS audit (remote head 4db9ff43, tree 2d237ac0 = local)

- **Credited cycle 429:** GPU-skinning variants, material
  keys, `canUseOpaqueGpuSkinning`, CPU-skinning requirement
  already in `GraphicsQualitySettings.swift` — untouched.
- **Credited:** `MacAvatarPoseCoordinator`
  (MacRenderBackend.swift) already is the single shared pose
  coordinator (state maps, revisions, JellyDoll, BoM slots,
  joint-override sync); macOS has one backend (Filament
  Metal, no GLES), so PR #112's two-backend deduplication
  translates to: no second pose copy may appear in a
  renderer, and the missing shared pieces land here.
- **Gaps:** no `selfPoserOverrides`, no mesh-Animesh gate, no
  unified rigged build/reskin decision layer.

## Fix

- `MacRenderBackend.swift`: `selfPoserOverrides`
  ([String: MacQuat], didSet dirty-all on change, same-map
  no-op), `poserOverrides(isSelf:)` self-only,
  `registerAnimeshIfMesh` (non-mesh filtered + evicted),
  `riggedBuildKind`, `shouldPrioritizeRiggedMesh`,
  `riggedBoneCount`, `riggedReskinDecision`,
  `riggedReskinWithinDistance` — exact Android guards.
  `AVATAR_SKIN_DISTANCE` stays a renderer parameter, not a
  copied constant.
- `MacRiggedSkinningUnifyTestVectors.swift` (new):
  `pinnedVectors454()`, 22 vectors mirroring the 3 trunk
  tests. pbxproj ID `…199`; next `…200`. Audit: ID defs
  unique, 299 Swift on disk = 299 buildFiles.

## Verification

- Python mirror of the decision logic: PASS.
- `swift_balance` (vectors.py import) `([], 0)` x2.
- No live-socket tests; no protocol behaviour invented.

## Gaps

- G-454-1: first Xcode run must execute `pinnedVectors454()`.
- G-454-2: when the Metal world view lands it must build via
  `riggedBuildKind`/`shouldPrioritizeRiggedMesh`, reskin via
  `riggedReskinDecision` + distance gate, pose-step with
  `poserOverrides(isSelf:)`, and write poser state only into
  this coordinator (poser pane wiring is that cycle's).

Remote: 21ec10751d8695c54c76ffc374eb840729795c9e, tree d68966c8882133876effe39cced900b208c8b040 (verified equal local/remote, parent 4db9ff43b8047760d8b9068697f04a80792f4fcf, 4 files read back). Vectors 22 python-mirror PASS; swift_balance ([],0) x2. Apple proof pending — UNVERIFIED-ON-APPLE.

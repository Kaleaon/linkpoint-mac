# Mirror cycle 588 (macOS) — static-instancing bounds + kinematic exclusion

Newest Android tip 2ece76dc (PR #756, relocate test
HTTP/AIS transports: UrlConnectionHttp to testFixtures,
misnamed OkHttpAisTransport renamed FakeAisTransport in
tests) changes no shell behaviour, so this cycle takes
the queued fallback Android PR #694, "Refresh instanced
batch bounds and exclude kinematic prims" (head
88bcb89f, merge a2f1efe7; WorldRenderer.kt +116/-49,
tests +89). Merged, not shipped in a release verified
here. Mirrored to Kaleaon/linkpoint-mac only; iOS shell
code/settings not copied.

## Contract mirrored

- Static-instancing eligibility now also excludes any
  prim with non-zero velocity, acceleration, or angular
  velocity, atop the existing avatar/non-prim,
  owner-avatar/attach-root, flexible, animesh,
  water-hidden, texture-animation, and media exclusions.
- Per-member bound radius from absolute scale and shared
  local half extents, floored at 0.05; batch AABB is the
  union of member spheres, half extents floored at 0.05.
- Reused-batch transform changes and in-place member
  updates recompute and re-apply the union box and mark
  shadow-scene motion dirty; a not-yet-ready renderable
  defers the refresh (boundsDirty) instead of dropping it.

Credited: MacSharedSceneCuller.swift,
MacFilamentRenderPolicy.swift — policy added, not
duplicated. Batch partitioning (2..64) predates #694.

## macOS parameters

Per-window renderer owns its batch pool; bounds are
world-space so window resize (frustum only) never
invalidates a union box and one window's batch never
culls another's scene. Filament-on-Metal
setAxisAlignedBoundingBox seam. No menu-bar/keyboard/
mouse surface; sandbox needs no file access.

## Defects not copied

Android re-checks eligibility only when batches re-form,
so a prim gaining kinematics while batched stays in the
batch until re-partition — here kinematics onset evicts
to singleton immediately. Android bound math propagates
NaN into a NaN union box (silent culling breakage) and
throws/indexes on empty or mismatched arrays — here
non-finite or mismatched input yields no box, and
non-finite kinematics count as moving.

## Verification / catch-up

swift_balance ([],0) on both new files via vectors.py
import; python replica of the vector logic PASS.
UNVERIFIED-ON-APPLE (no Xcode here).

- G-588-mac-1: live wiring into the macOS Filament
  renderer's static-instance pool (eligibility, radius,
  union box, eviction) per window.
- G-588-mac-2: Xcode build + macOS run.

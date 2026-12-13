# Mirror cycle 541 (macOS) — PR #341 parent-frame handling

Android PR #341 "Fix parent-frame handling across
SceneStore, CameraRig, and ViewerSession" (merge
1adc38c3, head dd4f72c0, base fea8865c, 9 files
+386/-81), read exactly via PAT gh.py
(GH_LIMIT=1000000). Mirrored to Kaleaon/linkpoint-mac
ONLY.

## What Android did

- SceneStore: linear velocity/acceleration extrapolate
  only for root objects (`parentId == 0`); parented
  objects ignore vehicle-echoed linear kinematics
  (seated avatars / child prims no longer
  double-advance). Angular velocity still dead-reckons
  for roots and non-avatar children (wheels,
  propellers), never for a parented avatar. One
  predicate (squared epsilon 1e-6) drives
  interpolation, motion-state recording and the
  active-mover set; dt clamps to 0.5 s; parent chains
  cap at depth 8; movers expand to descendants for
  the frame update set.
- CameraRig: live seat world frame (origin + rotation
  from the seat parent's interpolated world transform,
  refreshed per frame by both renderers, cleared on
  stand-up) rotates scripted sit eye/at offsets into
  world space; no frame falls back to avatar position
  + identity. `clearSitCamera` / force-mouselook clear
  offsets and frame; `copyFrom` carries all three.
  Sit pose needs both offsets, not both zero; a zero
  at-offset centres on the head.
- ViewerSession: `resolveAvatarWorldPosition` composes
  the scene parent chain, falling back to coarse radar
  only when the scene object or chain is missing.
  Distance, follow start/step and teleport-to-avatar
  consume the resolved world position, not the raw
  local seated offset.

## macOS translation

`MacParentFrame541.swift` + pinned vectors
(`pinnedVectors541`), pbxproj IDs 2CE/2CF:

- Same predicate matrix, epsilon, dt clamp, depth cap,
  mover vs frame-update-set distinction, sit-frame
  rotation/fallback/clear semantics, and scene-first /
  coarse-fallback avatar resolution, with Android's
  numeric examples pinned (vehicle 103.125 at
  dt 0.25 with zero seated drift, wheel 43 + yaw
  pi/8, 90-degree seat eye (180,87,26.5) / centre
  (180,91,25.8), seated friend (180,90,25.5) at
  exactly 10 m, coarse fallback (210,120,40)).
- macOS parameters: one session-scoped frame shared by
  every window (identical sit pose per window;
  per-window orbit stays local), View-menu Sit Camera
  status, People-window Follow/Teleport enablement and
  distance labels (coarse marked approximate), seated
  row VoiceOver label. Mouse + keyboard, multi-window
  resizable; no file IO, no entitlement/sandbox
  change.

Credited, not duplicated: MacSceneIndex.worldTransform
(parent-chain composition), MacAutoPilot cycle 184
(distance/step over caller-resolved target),
MotionInterpolation, MacSitLatch535.

## Defects not copied

1. Half-frames: Android `updateSitFrame` accepts
   origin without rotation (or vice versa) and mixes
   frames at resolve. Here the frame is atomic; a
   half/degenerate update clears it.
2. Ungated frame refresh: renderers keyed on
   `parentId` alone, so a frame could outlive
   `clearSitCamera`. Here updates require seated-on-
   parent; stand-up clears offsets + frame atomically.
3. Teleport coarse-z floor dropped when the four
   call sites unified on the new helper (coarse z was
   floored at agent z, default 25). Here the
   resolution carries its source and only teleport
   re-applies the floor, to coarse results only.
4. Non-finite kinematics relied on NaN comparison
   fall-through; here explicitly inactive, non-finite
   dt extrapolates zero. Cycles in the parent chain
   also resolve nil explicitly, not by depth alone.

## Verification

swift_balance ([],0) on both Swift files via
vectors.py import; python replica PASS. Policy only,
UNVERIFIED-ON-APPLE (no Xcode here).

Catch-up: G-541-1 live wiring (scene store predicate
at interpolation/motion recording, renderer per-frame
seat-frame refresh before camera resolve in every
window, People-window Follow/Teleport/distance on the
resolver); G-541-2 Xcode/Appetize verdict. Base
untouched (U-67; predicate + resolver are shared-core
candidates).

Landed: code b6cf41d92c299f48effc08a32a144f266fc1b949 (tree c12d60d870c2da287491968a2de66bfec59b8398) on parent
098faee40b025a01d42ef4c9237ef1bf6444dbc3, 4 files
+1016/-0, PATCH 200, readback verified; this
record-fill commit on top.

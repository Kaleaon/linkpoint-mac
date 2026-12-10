# Mirror cycle 415 (macOS) — CameraRig coupling

Target: CameraRig coupling chunk of Android `96331384`
(`96331384cc0617617a6f7446fd00bb86f71b55bb`, parent
`fe51689d`): core `CameraRig.kt` +313/-25 and new
`CameraRigCouplingTest.kt` (233 lines, 4 tests). Fetched via
`gh.py` (uppercase GET, GH_LIMIT raised) plus the fixed
`gh_file.py` blob read; contract below is from that source,
not invented. Cycle 414 mirrored the sky/materials half of
the same commit; this leg takes the coupling half only.

Remote macOS head at cycle start:
`936a8937f1a5871c3684ca0478a16acc30b16ec7`, tree
`0b6c063d0aeeb7cc8ca37f93aecf0315dc620a7f`; local mac-seed
HEAD tree identical — sync gate passed before editing.
Apple STATE lock: session 919 complete ~11:52 CST, no session
in flight. Disk 54 GB free, below the 55 GB floor:
source-only, no downloads.

## Android contract (verified this cycle)

- Modes relabelled: ORBIT "Follow" (locked behind avatar
  head), MOUSELOOK, FOCUS "Free Orbit", FREE_PAN
  "Camera Pan"; `couplesAvatarHeading` true only for
  ORBIT/MOUSELOOK.
- `lockedYawOffset` (0 = directly behind head); defaults
  pitch 0.32, distance 7.5, distance clamp 1.2..64.
- Drag: FREE_PAN pans at scale clamp(distance*0.0022,
  0.006, 0.09) with yaw untouched; other modes orbit
  -0.006 rad/px yaw, +0.004 rad/px pitch. Pan offset:
  right = (sin yaw, -cos yaw), z += deltaUp.
- Snap presets (yaw offset / pitch / distance / decouples):
  Behind 0/0.32/7.5/no, Shoulder 0.24/0.18/3.2/no,
  Front pi/0.14/3.8/yes, Left pi/2/0.18/4.6/yes,
  Right -pi/2/0.18/4.6/yes, Overhead 0/1.15/12.0/no.
  Decoupled snaps land in FOCUS, coupled in ORBIT with
  lockedYawOffset = preset offset; no cumulative drift.
- Custom angle `yaw|pitch|distance|1-or-0`: parse rejects
  blank/wrong field count/non-finite/bad flag, wraps yaw,
  clamps pitch -0.45..1.42 and distance 1.2..64.
- `resolveMovementStep`: coupled target yaw = cameraYaw -
  lockedYawOffset, camera-only target = current avatar yaw
  untouched; turn +/-1 when |yawDelta| > 0.03 rad (0.02
  with movement input) and autopilot idle; explicit turn
  wins; finished turn pulse dispatches one turn=0 settle;
  dispatch also on stateChanged or held input with refresh
  due / yaw changed. Cycle order Follow -> Free Orbit ->
  Camera Pan -> Mouselook; zoom into mouselook only from
  Follow, zoom out of mouselook past 0.2 m returns to
  Follow at 2.5 m.

## What landed (macOS, this cycle)

- `Linkpoint/CameraPresets.swift` (existing file, no new
  Swift file, no pbxproj change): `MacCameraRigMode`,
  `MacCameraSnapPreset`, `MacCameraSnapAngle`,
  `MacCameraMovementStep`, `MacCameraRigState` (orbit,
  mouse-drag, pan, zoom, enter-follow/orbit/pan,
  toggleMouselook, cycleMode, snap preset/custom, capture,
  avatarHeadingForMovement, resetToDefault,
  resolveMovementStep, wrapAngle), and
  `MacCameraRigCouplingTestVectors.checkAll()` mirroring
  the four trunk tests with the same inputs/expectations.
- Translation: touch drag -> mouse drag in points (same
  coefficients); mode/preset commands are menu-bar/keyboard
  surface on macOS, not touch controls. No live world view
  or Filament-on-Metal camera consumes this yet — pinned
  policy + vectors, not a running-renderer claim. The
  trunk's resolveMono eye-pose asserts are not mirrored
  (pose resolution outside this chunk); behind-head is
  pinned by yaw == avatarYaw + lockedYawOffset == 0.

## Verification

- Landed on remote mac main as
  `2fe0802ec153f630dd04cc1204dc978f3c0b8983`
  (parent `936a8937`, tree
  `349256e70b10dd85473d72cce53931c67ab4b0f7` = local
  tree; 2 files read back via `gh_commit.py`). This
  record-fill commit follows it.

- Swift balance via fixed `vectors.py` `swift_balance`,
  imported and called directly: 0 errors.
- Goldens recomputed in Python: drag -60 pt -> yaw 0.36;
  pan scale at 7.5 m = 0.0165, offset for (120,-80) at
  yaw 0.75 = (-1.35, 1.45, -1.32); Front at avatarYaw 1.0
  wraps to -2.1416. All match the vectors' expectations.
- No Swift/Xcode toolchain on this VM — Apple proof
  pending, UNVERIFIED-ON-APPLE until an Xcode/Appetize run.

## Remains (not this chunk)

- Live world-view wiring (mouse drag events, menu/keyboard
  mode commands, movement dispatch into the session).
- Rest of 96331384: login/wire/session, WorldScreen/UI,
  particles/terrain/water internals, FilamentRenderPolicy
  refraction/CSM/sync-throttle additions.

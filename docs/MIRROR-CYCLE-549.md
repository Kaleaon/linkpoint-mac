# Mirror cycle 549 (macOS) — clear sit camera on camera transitions

Origin: Android PR #403 "Clear sit camera on mode, preset,
custom angle, and bookmark transitions" (substantive
5b657651, merge dfc728a0, Android head 518cac30;
CameraRig.kt +9, CameraRigCouplingTest +151). Identified
independently from aaf71c41...518cac30 (12 commits: PR
#403 is the only substantive user-facing slice; #396/
#397/#400/#401/#402 are CI/Dependabot/OpenSim-test
tooling) and ecf69357...be4b4163 in linkpoint-base (65
commits, shared-core already landed in base under U-67,
not a shell slice). Fallback #279 COF-timeout therefore
does not preempt this cycle.

## Landed (policy + vectors, API-only)

Code commit 90f14891f653db8a14a16cc62afea8a2bd60c513
(parent bbfc4b3347fcecc2a9855eef97deb03165e52685,
tree fe92972556004d23ff181f0994b4129e7ef0c87c verified,
PATCH 200).

- `Linkpoint/MacSitCameraClear549.swift`
- `Linkpoint/MacSitCameraClear549TestVectors.swift`
- pbxproj IDs 2DE/2DF (unique; verified absent before insert)

Semantics, translated to macOS parameters (mouse +
keyboard, resizable multi-window, menu bar; no Compose,
no touch targets, no iOS code):

1. All nine transitions clear the sit camera FIRST,
   before the mode/preset/angle/bookmark mutation:
   focusOn, enterMovementFollow, enterCameraOnlyOrbit,
   enterCameraOnlyPan, toggleMouselook, cycleMode,
   snapToPreset, snapToCustomAngle, applyBookmark.
2. Clearing nils all four sit fields together
   (eye/at offsets, frame origin/rotation); a later
   return to ORBIT resolves the fresh orbit pose, never
   a stale seat-frame pose. PoseSource has no sit case.
3. Unconditional: mode no-ops (pan while already
   FREE_PAN) and both toggleMouselook directions clear.
4. cycleMode ORBIT -> FOCUS -> FREE_PAN -> MOUSELOOK
   -> ORBIT, clear on every step.
5. Coupled/decoupled presets and custom angles and
   bookmarks of any mode all clear.
6. Mouse/keyboard/menu-bar/programmatic source parity;
   exactly one world window owns the camera, requests
   from other windows route to the owner; key-window
   switch/resize/minimize/app-hide never clears.
   Camera-menu checkmark derives from resulting mode.
   focusOn distance clamp 1.2...48 m preserved.

Credited, not duplicated: MacSitLatch535 (latch timing),
MacCameraBookmark494 (bookmark codec/store),
CameraPresets.swift (preset/custom-angle values).

Defect not copied: Android raw `mode =` assignment
bypasses clearing; this contract has no raw-mode setter,
every host mode change routes through `apply`.

## Verification

swift_balance ([], 0) on both Swift files via vectors.py
import; python replica of the 17 goldens x 4 sources +
partial/routed/window-event/checkmark/clamp cases PASS.
No Xcode on this VM — UNVERIFIED-ON-APPLE.

## Catch-up

- G-549-mac-1: live wiring — route CameraRig/session
  mode, preset, custom-angle, and bookmark transitions
  (mouse, keyboard, Camera menu) through this policy in
  the owning world window; refresh sit chrome on
  discardedSitCamera.
- G-549-mac-2: Xcode/Appetize compile + test verdict.

mac-seed flag-held c511+c519 material untouched; landing
was API-only against the fresh-read remote head.

# U-33 XR step 2 — macOS leg (mirror cycle 73)

## Target

The Studio landing on Kaleaon/Linkpoint-Android remote main
`cb2c91d2` (Dec 2, 2026, 12:14 CST; tree `89e769aa`) — "feat: add
media support and diagnostic telemetry". This leg mirrors the
landing's XR surface: `OpenXrSessionManager.kt` (blob
`c3db268a2940c357e95c363a01d16479dcdec1a5`), as a CONTRACT / SPEC
doc only. NO native code, no macOS XR runtime decision (UNDECIDED
— Joe's call, if ever; this leg does not decide it), no design treatment.

The iOS leg is a separate repo/subagent; nothing here is iOS code.
Nothing in this doc touches base-seed. No WORK-QUEUE claim.

## The honest headline: the trunk surface is a probe + IMU tracker, not a session

Read the blob before assuming the name. `OpenXrSessionManager`
does NOT create an OpenXR session, does NOT create a swapchain,
and does NOT run a frame loop. There is no `xrCreateInstance`,
no `xrCreateSwapchain`, no `xrWaitFrame` / `xrBeginFrame` /
`xrLocateViews` anywhere in the file. What it actually does:

1. **Probes** for an installed Android OpenXR runtime (an
   `org.khronos.openxr.OpenXRRuntimeService` intent query, then a
   known-package list: Android XR, Meta Horizon OS, Pico XR,
   Monado, Steam Link XR).
2. **Binds Android's hardware rotation-vector sensor**
   (`TYPE_GAME_ROTATION_VECTOR`, falling back to
   `TYPE_ROTATION_VECTOR`) and streams head-pose quaternions
   into `CameraRig.stereo` via an `onHeadPose` callback.
3. Tracks yaw/pitch degrees and a recenter (zero-the-pose)
   operation.

The "session" in the name is the Android-side session-manager
shape (probe → track → stop), not an OpenXR `XrSession`. This
doc mirrors the surface AS IT IS and records the three missing
pieces (session creation, swapchain, frame loop) as ABSENT from
the trunk surface — not as work to invent on macOS.

## Trunk surface table

| Trunk surface (`OpenXrSessionManager.kt`) | What it is | macOS translation |
| --- | --- | --- |
| `XrRuntimeStatus` (data class) | `openXrDetected`, `runtimeName` (default "Cardboard / Stereo IMU"), `hasRotationSensor`, `trackingActive`, `headYawDeg`, `headPitchDeg` | `MacXrSessionStep2Status` — same six fields; `runtimeName` default on macOS is "No XR runtime" (see probe row) |
| `probeRuntime()` | Intent query for `OpenXRRuntimeService`, then known packages; label by package substring (oculus/meta, google/android.xr, pico, monado); no runtime + sensor -> "Stereo + Hardware IMU"; no runtime + no sensor -> "Stereo Side-by-Side" | macOS has no `OpenXRRuntimeService` intent, no package manager, and no shipped OpenXR runtime (Monado does not ship macOS; Steam Link XR is Windows/Android). The macOS probe returns Absent with the oracle wording ("No XR runtime found on this device") — the same honest degrade as cycle-71's `NoRuntimeMacXrProbe` (`MacXrRuntimeProbe.swift`) |
| `startTracking()` | Registers the rotation-vector sensor at `SENSOR_DELAY_GAME`, zeroes the base orientation; no-op when already active or when no sensor exists | No rotation-vector sensor on macOS. `startTracking` has no source to register — the call is a no-op that reports tracking INACTIVE, never a crash |
| `stopTracking()` | Unregisters the listener, resets the delta quaternion, invokes `onHeadPose(IDENTITY)`, zeroes yaw/pitch | Same state reset on macOS (delta -> identity, yaw/pitch -> 0); there is no listener to unregister |
| `recenter()` | `baseOrientationInv = conjugate(lastRawQuat)`; delta -> identity; `onHeadPose(IDENTITY)`; yaw/pitch -> 0 | Same state reset on macOS; with no live sensor the recenter is a no-op on the (identity) base |
| `onSensorChanged(event)` | `SensorManager.getQuaternionFromVector` -> [w,x,y,z] in ENU (Z-up) space, normalised; delta = invBase * raw, normalised; `onHeadPose(delta)`; yaw = atan2 path, pitch = asin path (clamped ±1) | No sensor events on macOS. The quaternion math (normalise-first, delta = invBase * raw, yaw/pitch extraction) is the SAME math cycle-71 landed in `MacXrCameraRig.rotate` / `eyeViews` — the pose consumer is shared, the pose SOURCE is absent |
| `onAccuracyChanged` | No-op | No-op |
| `KNOWN_XR_PACKAGES` | `com.google.android.xr.runtime`, `com.oculus.vrruntimeservice`, `com.meta.xr.runtime`, `com.pvr.openxr`, `org.freedesktop.monado.openxr_runtime` | No macOS counterpart — there is no macOS package list to probe. Recorded so nobody re-invents one |

## What is NOT in the trunk surface (do not invent)

- **Session creation**: no `xrCreateInstance`, no `xrGetSystem`,
  no `xrCreateSession`. The cycle-71 `MacXrSessionController`
  state machine (IDLE → PROBING → READY → SESSION_RUNNING →
  SESSION_STOPPED → IDLE, NO_RUNTIME terminal) already covers
  the session-shape half; step 2 adds nothing to it.
- **Swapchain**: no `xrCreateSwapchain`, no swapchain images,
  no `XrSwapchainImageBaseHeader`. The per-eye views come from
  cycle-71's `MacXrCameraRig.eyeViews` + `fovToProjection` —
  the projection half already exists; the swapchain half does
  not, on either platform.
- **Frame loop**: no `xrWaitFrame`, `xrBeginFrame`,
  `xrLocateViews`, `xrEndFrame`. The trunk's per-frame work is
  the sensor callback feeding `onHeadPose`; on macOS there is
  no per-frame source at all.
- **Runtime choice**: the trunk detects runtimes; it does not
  pick one for macOS, and neither does this leg. NO macOS XR
  runtime is decided (UNDECIDED — Joe's call, if ever).

## Relation to the cycle-71 seam

Cycle 71 landed the seam from design §9: `MacXrCameraRig.swift`
(head pose -> per-eye views + projections), `MacXrSessionController.swift`
(the state machine), `MacXrRuntimeProbe.swift` (probe result
shapes + the `NoRuntimeMacXrProbe` stub). Cycle 72 re-verified
those three files against the committed trunk seam (`94a86e5`)
and closed the drift (quaternion normalisation, flat-eye
aliasing, ERROR latch). Step 2 does not change any of the three:
it maps the trunk's session-manager surface onto them and
records where the surface ends. The next XR chunk — IF Joe ever
calls for it — starts from this doc's absent-list, not from a
guess.

## macOS parameters

- Multi-window resizable desktop UI, menu bar, mouse + keyboard
  input. The XR status (runtime name, tracking state, yaw/pitch)
  belongs in a status readout in the session window / menu bar —
  keyboard-first, Return submits, Escape dismisses — not in a
  phone-style sheet. No touch, no safe areas, no notch.
- Platform string is "Mac OS X" (never the base default
  "Android").
- No native code in this leg. No XR loader is linked, no
  framework is added to the pbxproj, no entitlement changes.

## Verification

Vectors in `cycle73-macos-vectors.py` (R1c): the trunk blob sha,
the probe + IMU surface, the three absent pieces, the macOS
probe-absent mapping, and the undecided-runtime statement are
all pinned as string checks against this doc. No Xcode compile
here — Apple proof pending.

# U-33 XR seam — macOS leg (Phase 6 spike step 1, mirror cycle 71)

## Target

Phase 6 XR spike step 1 — the XR seam (design §9 + U-33), mirrored
from the design §9 spec (session 274, Dec 2, 2026). The Android trunk
seam code is still in flight/uncommitted at this leg's start; this leg
mirrors the DESIGN spec in macOS parameters, and cycle 72 re-verifies
against the landed trunk. The design is the mirror's authority here
(cycle-14 precedent: design lands first, code follows).

## What landed (5 files, +504/−0)

- `Linkpoint/MacXrCameraRig.swift` (new): head pose → per-eye views
  (`XrCameraRig`) + `fovToProjection` / symmetric projection. Identity
  looks along +X, up +Z (trunk orbit camera convention); per eye
  forward = q·(1,0,0), up = q·(0,0,1), right = q·(0,1,0); eye =
  head ± (IPD/2)·right (left −, right +); target = eye + forward —
  the exact triple Filament `Camera.lookAt(eye, target, up)` takes.
  Default IPD 0.064 m is the trunk fallback ONLY — the live path uses
  per-eye poses from `xrLocateViews` verbatim. Flat mode: both eyes
  take the orbit camera's eye/target/up. `fovToProjection` builds the
  asymmetric-frustum 4×4 (row-major [Double] 16, OpenGL clip: near →
  NDC z −1, far → +1) from the runtime's per-eye `XrFovf`; the
  symmetric helper matches the flat world's 60° vertical. The rig
  never re-derives the flat projection.
- `Linkpoint/MacXrSessionController.swift` (new): the session state
  machine — IDLE → PROBING → READY → SESSION_RUNNING →
  SESSION_STOPPED → IDLE, NO_RUNTIME as the probe-failure terminal
  from PROBING (reset returns to IDLE), ERROR reachable from any
  state on a failed transition. Only the legal edges exist; anything
  else throws `MacXrSessionError.illegalTransition`. The controller
  owns no native handle.
- `Linkpoint/MacXrRuntimeProbe.swift` (new): `MacXrRuntimeProbe`
  protocol + `MacXrProbeResult` (`Present` / `Absent(reason,
  xrResult)` / `LoaderMissing(reason)`; `xrResult` nullable — null
  means no native probe ran) + the shipped stub
  `NoRuntimeMacXrProbe`, which returns `Absent("No XR runtime found
  on this device", nil)` — the honest degrade, never a crash.
- `Linkpoint.xcodeproj/project.pbxproj`: 3 build files + 3 file refs
  (build `...DD`/`...DE`/`...DF`, refs `...DD`/`...DE`/`...DF`).
- `docs/U33-XR-SEAM-MACOS.md` (new): this spec.
- `docs/MIRROR-CYCLE-71.md` (new): the cycle record.

## macOS parameters

The rig is input- and window-agnostic by design, but the session
that will own it on macOS is a desktop session: mouse + keyboard
input, multi-window resizable desktop UI, menu bar, macOS
entitlements/sandbox and file-access conventions. The flat fallback
eye is the desktop orbit camera; any future in-headset UI maps from
the Pass-2 HUD/cockpit model, not from a phone layout. The probe
result carries no UI — on macOS the "No XR runtime found" surface
is a desktop window with a way back, not a phone activity with a
Back button.

## What this leg does NOT decide

- NO macOS XR runtime is decided here. The probe is
  runtime-agnostic; there is no OpenXR loader on macOS in this step
  and no native handle anywhere in the seam. A macOS runtime
  decision (if one ever exists — OpenXR on macOS is not a settled
  thing) is a future step, Joe's call.
- NO native bridge: no session/swapchain creation, no swapchain
  images as Filament external render targets, no controller
  profiles, no in-headset UI (bridge step 2, device-gated).
- NO re-derivation of the flat projection; no invented runtime
  behaviour (no device here); IPD split is fallback-only; no
  Cardboard/GVR anywhere.

## Pinned facts (design §9, not re-decided)

Loader Khronos 1.1.65 staged at `~/workspace/tools/openxr/v1.1.65/`
(`openxr_loader_for_android-1.1.65.aar` — Android-side staging; the
macOS seam uses none of it). Trunk minSdk 26 > loader AAR 24.
Graphics binding Vulkan (`XrGraphicsBindingVulkanKHR` — Filament on
Vulkan on Android; on macOS Filament is on Metal, and the bridge
step will have to say what that means for the binding — NOT this
step). Reference space LOCAL. U-33 (§14) advances by the seam only.

## Trunk pins

Design §9 (session 274, Dec 2, 2026) is the authority — the trunk
seam code was uncommitted at this leg's start (Android session 274
IN PROGRESS, local Android HEAD c01934f == remote aee881cb). Cycle
72 re-verifies this leg against the landed trunk (`core/.../xr/`)
and closes any drift. The pure-Swift files here were written from
the design semantics directly, NOT copied from the iOS leg's piece.

## Verification

Vectors `hidden_files/cycle71-macos-xr-seam-vectors.py` (Apple
goal): R1 transliterates the spec's own test vectors (identity pose,
90° yaw, IPD split, flat mode, fovToProjection symmetric 60° +
asymmetric, state-machine legal/illegal edges, probe Absent);
R2 pins design §9 literals; R3 landed-Swift checks + balance
scanner over all Swift files + scanner self-tests; R4 pbxproj
referential validation (no duplicate ids) + tree discipline;
R5 OpenSim HTTP 404. Plain run 70/0/3; --landed 73/0/0 ALL PASS.
No Xcode compile on this VM — Apple proof pending. Cycle 72:
plain run 75/1/3 (single failure R5, OpenSim down — environmental,
grid back to HTTP 404 by the --landed run);
--landed 79/0/0 ALL PASS after the follow-up push
(see docs/MIRROR-CYCLE-72.md).

## Cycle 72 re-verification (trunk 94a86e5)

Re-verified against committed trunk `94a86e5` (local Android,
Dec 2, 2026, 11:51 CST; remote Android main still `aee881cb`).
Rig math, projection, state machine, probe shapes all agree with
the trunk. Drift closed this cycle:

1. **flatEyeViews — CONFIRMED, no change.** The trunk STILL
   returns `view to view` (one shared `EyeView` instance); the
   aliasing observation was NOT fixed. Swift structs are value
   types — `MacXrEyeView` and its `[Double]` fields are copied on
   assignment — so the macOS flat mode has no aliasing: mutating
   `left.eye` cannot mutate `right.eye`. The behaviour is NOT
   changed to match a Kotlin aliasing hazard.
2. **ERROR-latch reading — PINNED, no behaviour change.** Trunk
   KDoc (`XrSession.kt:59-60`): "Anything else throws
   `IllegalStateException`. A probe that throws is latched as
   `ERROR` (with `lastError`) instead of propagating." The reading:
   a *failed transition* is a legal transition attempted that
   fails internally (the probe throwing); illegal calls throw.
   The Swift controller expresses this with its split API
   (`beginProbe` / `probeSucceeded` / `probeFailed` + manual
   `fail()`), because its probe protocol is non-throwing.
3. **No 90° pitch test in the trunk suite — VECTORS ADDED.** The
   90° pitch + 90° roll goldens from the cycle-71 parity spec are
   now R1 checks T9/T10 in the vectors script.
4. **Quaternion normalisation — FOUND + FIXED.** `rotate` did not
   normalise the quaternion, unlike trunk `rotateVector`. Unit
   quaternions agreed and `(0,0,0,2)`/zero-norm gave the identity
   in both, but a scaled non-unit quaternion with a non-zero xyz
   part rotated wrong (2× the 90° yaw gave forward (−3, 4, 0)
   instead of (0, 1, 0)). `rotate` now normalises first;
   zero-norm (< 1e-9) returns the vector unchanged — the trunk
   rule, verbatim. Pinned by R1 T11a/T11b and R3.18.
5. **No `lastError` carrier — REPORTED, not changed.** The trunk
   latches the throwing probe's throwable in `lastError`;
   `MacXrSessionController` has no `lastError` and its probe
   protocol is non-throwing, so `fail()` is a manual any-state
   edge. The fix belongs to bridge step 2, when a throwing native
   probe exists.

Minor guard-strictness notes (reported, not changed): the Swift
rig does not carry the trunk's finite/non-empty-frustum/IPD
preconditions; valid-input results agree (T5/T6 goldens match the
trunk values exactly). `symmetricProjection` takes degrees vs the
trunk's radians — a deliberate, documented translation. The
split probe API (PROBING observable) vs the trunk's single
`probeRuntime()` (PROBING transient) is likewise a deliberate
translation of the same state table.

Cycle 72 vectors: plain run 75/1/3 (single failure R5 — the
OpenSim grid is DOWN: service `opensim` inactive, port 9000
refusing connections, confirmed twice; was up at session 459b
~12:05 CST; read-only probe per the brief, no restart attempted
— environmental, not a seam failure). --landed run follows the
push; see `docs/MIRROR-CYCLE-72.md`.

## Pending (not this cycle)

- Trunk push to Android remote main (session 274's) — this leg
  verified against local `94a86e5`; re-check the remote tree once
  it lands.
- `lastError` carrier for the Swift controller (bridge step 2).
- Native bridge step 2 (session + swapchain, swapchain images as
  Filament external render targets on Metal, controller profiles,
  in-headset UI) — device-gated, and the Metal graphics binding
  question is open until then.
- macOS XR runtime decision (Joe's call, if ever).
- First Xcode build (items in the adapter banners); live session
  attach (`MacViewerSession` has no connect() yet); U-67 IN PROGRESS.

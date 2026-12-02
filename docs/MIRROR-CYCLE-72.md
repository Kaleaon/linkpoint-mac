# Mirror cycle 72 — macOS leg (Phase 6 XR spike step 1, re-verification / delta)

## Target

Phase 6 XR spike step 1 (XR seam, design §9 + U-33) — RE-VERIFICATION /
DELTA mirror against the trunk push-candidate. The trunk seam is
committed locally as Android `94a86e5` (Dec 2, 2026, 11:51 CST;
`XrCameraRig.kt`, `XrSession.kt`, `XrCameraRigTest.kt`,
`XrSessionTest.kt`) and NOT yet on the remote (remote Android main
still `aee881cb` — that push is Android session 274's, not this
leg's). This leg re-verifies the cycle-71 macOS Swift files against
committed `94a86e5` and closes the drift. No new Swift files; no
pbxproj change.

## Re-verification against trunk 94a86e5

Rig math, projection, state machine, probe shapes — all re-checked
against the committed trunk files (read-only in
`~/workspace/linkpoint-android`).

- `XrCameraRig.kt`: `rotateVector` normalises the quaternion first
  (zero-norm → identity); `eyeView` IPD split, `flatEyeViews`,
  `fovToProjection` asymmetric frustum, `symmetricProjection`
  (radians), `project` — all match the cycle-71 Swift semantics.
- `XrSession.kt`: state enum, `probeRuntime` / `beginSession` /
  `endSession` / `reset` edges, probe result shapes, `NoRuntimeXrProbe`
  wording — all match.
- `XrCameraRigTest.kt` (9 tests) + `XrSessionTest.kt` (7 tests):
  identity, 90° yaw, zero-IPD, non-unit/zero quaternion, flat,
  symmetric near/far, asymmetric edges, invalid inputs; happy path,
  Absent/LoaderMissing, throwing-probe latch, illegal transitions,
  stub degrade. No 90° pitch test in the suite (drift item 3).

## Drift items

1. **flatEyeViews — CONFIRMED, no change.** The trunk STILL returns
   `view to view` (`XrCameraRig.kt`: the single shared `EyeView`
   instance). The shared-instance aliasing observation was NOT
   fixed in the trunk. Swift structs are value types: `MacXrEyeView`
   (and its `[Double]` fields, copy-on-write) are copied on
   assignment, so the macOS flat mode has no aliasing — mutating
   `left.eye` cannot mutate `right.eye`. Recorded in
   `docs/U33-XR-SEAM-MACOS.md`; the behaviour is NOT changed to
   match a Kotlin aliasing hazard.
2. **ERROR-latch reading — PINNED in the doc, no behaviour change.**
   Trunk KDoc (`XrSession.kt:59-60`): "Anything else throws
   `IllegalStateException`. A probe that throws is latched as
   `ERROR` (with `lastError`) instead of propagating." The same
   reading is now pinned in `docs/U33-XR-SEAM-MACOS.md`: a *failed
   transition* = a legal transition attempted that fails internally
   (the probe throwing); illegal calls throw. The Swift controller
   expresses this with its split API (`beginProbe` /
   `probeSucceeded` / `probeFailed` + manual `fail()`), because its
   probe protocol is non-throwing.
3. **No 90° pitch test in the trunk suite — VECTORS ADDED.** The
   90° pitch + 90° roll goldens from the cycle-71 parity spec are
   now R1 checks T9/T10 in
   `hidden_files/cycle71-macos-xr-seam-vectors.py` (head (10, 20,
   1.7): pitch — LEFT eye (10, 19.968, 1.7), target (10, 19.968,
   0.7), up (1, 0, 0); RIGHT eye (10, 20.032, 1.7), target
   (10, 20.032, 0.7), up (1, 0, 0); roll — LEFT eye (10, 20,
   1.668), target (11, 20, 1.668), up (0, −1, 0); RIGHT eye
   (10, 20, 1.732), target (11, 20, 1.732), up (0, −1, 0)).
4. **Quaternion normalisation — FOUND + FIXED this cycle.** The
   cycle-71 Swift `MacXrCameraRig.rotate` did NOT normalise the
   quaternion, unlike trunk `rotateVector`. For unit quaternions
   the two agree (all cycle-71 vectors pass), and `(0,0,0,2)` /
   zero-norm happen to give the identity in both — but a scaled
   non-unit quaternion with a non-zero xyz part rotated WRONG
   (2× the 90° yaw quaternion gave forward (−3, 4, 0) instead of
   (0, 1, 0)). Fixed: `rotate` now normalises first, zero-norm
   (< 1e-9) returns the vector unchanged — the trunk rule,
   verbatim. Pinned by new R1 checks T11a/T11b and R3.18.
5. **No `lastError` carrier in the Swift controller — REPORTED, not
   changed.** The trunk latches the throwing probe's throwable in
   `lastError`; `MacXrSessionController` has no `lastError` and its
   probe protocol is non-throwing, so there is no throwable to
   carry and `fail()` is a manual any-state edge. Doc-pinned as a
   known gap; the fix belongs to bridge step 2, when a throwing
   native probe exists (add `lastError` + a `fail(with:)` latch
   then, keeping `fail()`).

Minor guard-strictness notes (reported, not changed): the Swift
rig does not carry the trunk's finite/non-empty-frustum/IPD
preconditions (`fovToProjection` checks only `near > 0 && far >
near`; `eyeViews` does not check IPD ≥ 0 or finiteness). Valid-input
results agree — the T5/T6 goldens match the trunk values exactly —
so this is guard depth, not a math divergence. `symmetricProjection`
takes degrees on macOS vs radians in the trunk — a deliberate,
documented translation (values agree). The Swift split probe API
(`beginProbe`/`probeSucceeded`/`probeFailed`, PROBING observable)
vs the trunk's single `probeRuntime()` (PROBING transient inside)
is likewise a deliberate translation of the same state table.

## What landed

- `Linkpoint/MacXrCameraRig.swift` (modified): `rotate` normalises
  the quaternion first, zero-norm → identity.
- `docs/U33-XR-SEAM-MACOS.md` (modified): cycle-72 section pinning
  drift items 1–5.
- `docs/MIRROR-CYCLE-72.md` (new): this record.
- No new Swift files; no pbxproj change (live max still build
  `...DF` / ref `...DF`, 133 Swift files).

## Shas

- Code commit (remote): `b05b253d18cb0752edb210a2624e48a5ad76a88b`
  (local `314fe40264ac8e78dc6558f6bb8183b0c1b8378c`, tree
  `7fd700e7be18450f4507095382dfc7236b0463aa`, parent `6cce441c`)
- Record commit (remote): `55623e1015ffe65bc9027412bdde3885909e829b`
  (local `4133848965343eb3905a9d9500484b22994ac6bd`, tree
  `45fec5131285c4802a6719a4e08151306c2d12dd`, parent `b05b253d`)
- Follow-up commit (remote): this commit — it fills the --landed
  counts below; its sha is the remote HEAD (see the head readback
  in the Apple STATE.md entry).

## Verification

Vectors `hidden_files/cycle71-macos-xr-seam-vectors.py` (Apple
goal): plain 75/1/3 (single failure R5 — OpenSim grid down at
plain-run time, environmental, confirmed twice; service `opensim`
inactive, port 9000 refusing connections; the grid answered HTTP
404 again by the --landed run); --landed 79/0/0 ALL PASS. No Xcode compile on this VM —
Apple proof pending. No macOS XR runtime decided; the probe stays
runtime-agnostic. No native bridge/session/swapchain/device leg.
No live session attach (`MacViewerSession` has no connect() yet).
No iOS code. No live-socket MockGrid tests. OpenSim HTTP 404.
Disk 41 GB free (BELOW the 55 GB floor; source-only, no downloads).

## Still open

- Trunk push to Android remote main (session 274's) — this leg
  verified against local `94a86e5`; re-check the remote tree once
  it lands.
- `lastError` carrier for the Swift controller (bridge step 2).
- Native bridge step 2 (device-gated); macOS XR runtime decision
  (Joe's call, if ever); first Xcode build; live session attach;
  U-67 IN PROGRESS.

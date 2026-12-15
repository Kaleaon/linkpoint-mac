# Mirror cycle 594 — macOS leg

Target: Android PR #662, "feat(gles): offscreen scaled scene FBO
with bilinear composite and draw-distance scaling"
(GlesRenderScaleController, GlesPostBloomPass allocation plan +
finishAndBlitToDefault, GlesWorldRenderer effective draw distance /
governor forwarding / telemetry, GraphicsSettingsSection ES 3.0+
dynamic-resolution gating; 6 files).

## Contract mirrored

- Discrete render-scale ladder 0.50/0.65/0.72/0.80/0.90/1.00 with
  0.03 hysteresis and 500 ms transition cooldown; first transition
  immediate, explicit mode switches force-immediate, a profile
  ceiling below the current scale bypasses hysteresis (not the
  cooldown). Load correction is the square root of target/EMA frame
  time past a 1.08 pressure ratio, clamped to the profile.
- Conditional allocation: scaled-scene-only (Battery Saver /
  picture-in-picture equivalents) allocates the scene target alone;
  half-resolution bloom/DoF targets and the sampleable depth texture
  exist only while those effects are active; unsupported or broken
  offscreen allocates nothing and renders direct at 1.00.
- Bilinear composite of the scaled scene to the native viewport,
  HUD afterwards at full native resolution; cubemap/stereo capture
  paths untouched.
- Governor-scaled effective draw distance with the 64 m floor (a
  user-chosen lower distance stays the floor), user setting never
  mutated; telemetry reports the real applied scale percent.
- Even scene dimensions, 16 px floor per axis.

## macOS translation

Metal render targets, one controller + target set per NSWindow
(multi-window desktop; per-display backing scale factors). Live-
resize end, display move, and View-menu Dynamic Resolution toggle
are the force-immediate events; intermediate live-resize sizes ride
the cooldown. Composite is a bilinear scale into the window
drawable at native backing pixels with SwiftUI/HUD overlays after.
Formats pinned as plan values (bgra8Unorm drawable match,
rgba16Float HDR scene, depth32Float), storage private. No new
entitlements. Credited existing work: GraphicsQualitySettings
dynamic-resolution profile resolution and AdaptiveQuality tiers —
not redone. iOS/Android shell code and settings were not copied.

## Origin defects not copied

- NaN raw scale silently quantized to 0.50; NaN timings silently
  meant no load. Here non-finite values fail closed (1.00 direct /
  no load scaling).
- Clock regression bypassed the cooldown. Here it holds.
- Broken FBO latched forever. Here the per-window latch retries
  once on an explicit force-immediate event, never per frame.
- No maximum-dimension guard. Allocation fails closed above the
  16384 Metal texture cap.
- Effect targets could outlive the scene size they were built for.
  Plans carry a generation token; stale-generation composites are
  refused and reuse decisions force reallocation.
- Pinned quirk: the 0.03 hysteresis band is narrower than half of
  every ladder gap, so in-band raw targets quantize back to the
  current step (decision surfaces as alreadyAtTarget).

## Files

- `Linkpoint/MacScaledSceneTarget594.swift` — controller,
  allocation plan, composite plan, draw distance, telemetry.
- `Linkpoint/MacScaledSceneTarget594TestVectors.swift` —
  `pinnedVectors594()`.
- `Linkpoint.xcodeproj/project.pbxproj` — IDs 354/355.

## Verification

swift_balance ([], 0) on both Swift files via the fixed vectors.py
import; python replica of quantization/dimensions/draw-distance
PASS. No Xcode on this VM — UNVERIFIED-ON-APPLE.

Catch-up: G-594-mac-1 live wiring into the per-window Metal
renderer (target allocation, blit composite, menu toggle,
telemetry), G-594-mac-2 Xcode/macOS run. #540 remainder still owed
from earlier cycles; not conflated with this leg.

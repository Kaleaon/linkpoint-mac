# Mirror cycle 597 (macOS): PlanetRenderer budgets

Target: Android PR #798 (merge 1aebebab, head 2779b6c8, 11 files)
— device-tier quality/mesh budgets, memory-trim draining,
adaptive 30 FPS pacing and fail-fast GLES 2.0 pre-flight for
Linkpoint Worlds `PlanetRenderer`/`PlanetScreen`, keeping
Worlds decoupled from Second Life.

Audit at mac main 46cbb888: no planet-renderer budget contract
existed (credited prior work: GraphicsQualitySettings
dynamic-resolution/pacing gates, MacThermalHeadroom509 tiers,
MacMemoryPressure dispatch). This leg lands the policy only;
no live renderer consumes it yet.

## macOS translation (own parameters, not an Android/iOS copy)

- Profile from device tier + Low Power Mode + thermal tier +
  window occlusion: mesh 24/16 constrained (5,484 vertices) vs
  48/32 standard/high (20,940), Low-Mid 36/24; FXAA/TAA/temporal
  dithering off and MSAA capped to 1 when constrained or
  throttled; post-processing stays on. Dynamic resolution:
  constrained 0.60-1.00, pre-throttle max 0.90, throttled and
  Low Power 0.50-0.72, otherwise 0.70-1.00.
- 30 FPS cap (33,333,333 ns interval, 2 ms tolerance) under
  constrained tier, Low Power Mode, throttled thermal state or
  an occluded/miniaturised window — NSWindow occlusionState
  replaces Android PiP. Explicit cap-reason set.
- Trim contract keyed per window: planet and SL windows
  coexist, requests coalesce to the highest tier, started
  windows drain on the next frame, stopped windows drain now
  with flush-and-wait, destroyed windows never drain, and
  SL-only GPU invalidation never reaches the planet window.
- Pre-flight is Metal availability + recorded Filament init
  failure (no GLES/Vulkan probe). Unsupported: no native init,
  no renderer construction, notice in that window, Leave
  (menu + Cmd-W) always enabled. Menu bar: View > Planet
  Quality. No entitlement added, no user file access.

## Defects in the origin deliberately not copied

- PR text claimed GLES 2.0 skips construction and shows a
  localized notice; the diff still constructed a fallback
  renderer and touched no string catalogs. Unsupported here is
  explicit and total.
- `resolveRenderProfile` mesh resolution ignored quality and
  battery saver while `resolveMeshResolution` honoured them.
  One unified resolver here.
- Single weak registry slot: registering the planet renderer
  clobbered the SL engine. Keyed per window here.
- Live profile changes implied a mesh resolution never rebuilt.
  `remeshPlan` is explicit and defers while occluded.
- Pacing cap was passed as a parameter named
  `batterySaverEnabled` for every cap reason.

## Files

- `Linkpoint/MacPlanetRendererBudget597.swift` — policy.
- `Linkpoint/MacPlanetRendererBudget597TestVectors.swift` —
  pinned vectors.
- `Linkpoint.xcodeproj/project.pbxproj` — target membership
  (ids 360/361).

## Verification

swift_balance ([], 0) on both Swift files via vectors.py
import; python replica of the pinned vectors PASS (recorded
in the cycle report). No Xcode on this VM —
UNVERIFIED-ON-APPLE.

## Catch-ups

- G-597-mac-1 live wiring: planet renderer/window host binds
  profile to Filament View options (pre-allocated option
  structs), occlusion + Low Power + thermal observers,
  memory-pressure trim dispatch, Metal pre-flight before
  native init, View > Planet Quality menu, remesh rebuild.
- G-597-mac-2 Xcode build + macOS run verdict.

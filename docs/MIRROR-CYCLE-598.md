# Mirror cycle 598 (macOS) — unified effects budgets

Target: Android PR #765, merge de425195
"unify light/particle/weather budgets explicitly"
(13 files): SharedEffectsBudgetResolver unifying
GraphicsPreset ceilings, DeviceTier ceilings, draw
distance, AdaptiveFrameGovernor snapshot scales
(localLightScale / allowProjectorPrefetch /
weatherDropScale / shelterIntervalScale added), and
Battery Saver / thermal hard overrides, wired into
both Filament and GLES renderers; WeatherRenderer
shrinks its draw count instead of reallocating.

macOS translation (mouse+keyboard, multi-window
resizable, menu bar, sandbox; Swift+SwiftUI,
Filament/Metal; never an iOS copy): single
local-light budget (no GLES arm on mac), Low Power
Mode for Battery Saver, MacThermalHeadroom509
.throttled as the thermal flag, per-process budget
shared across windows (never multiplied by window
count), menu-bar status label. Credited untouched:
MacGraphicsPreset, MacAdaptiveFrameGovernor,
MacThermalHeadroom509 — none carried explicit
preset/tier light-particle-weather ceilings or a
unified resolver; that was the gap.

- `Linkpoint/MacEffectsBudget598.swift` — preset
  ceilings by level (lights 6/10/16/20/24/24/24,
  particles 256/512/1024/1280/1536×3, drops
  256/384/640/768/1024×3), device-tier ceilings
  (6/256/256, 16/1024/640, 24/1536/1024), governor
  tier defaults, hard-throttle override, light
  range (effective draw ∧ user draw ∧ 256 m far
  clip), shelter interval, drop-count/index clamps,
  shared multi-window budget, menu label.
- `Linkpoint/MacEffectsBudget598TestVectors.swift`
  — golden checks incl. Android test values.
- `Linkpoint.xcodeproj/project.pbxproj` — both
  files registered (ids 362/363), additions only.

Defects not copied: Android applies the device-tier
ceiling only to CONSTRAINED, so STANDARD + Ultra
exceeds its stated hardware ceiling — here
min(preset, tier) applies to every tier. Android
feeds NaN scales into roundToInt (throws) and
leaves the shelter interval unbounded — here
non-finite inputs sanitize to defaults and the
interval caps at 10 s. Ties-to-even rounding kept
(Kotlin roundToInt), min 1 local light kept.

Verification: python replica PASS (8 cases),
swift_balance ([],0) both files via vectors.py
import, pbxproj diff vs remote head additions only.
No Xcode — UNVERIFIED-ON-APPLE.

Catch-up: G-598-mac-1 live wiring (Metal loop
consumes resolved budget per frame, Low Power /
thermalState observers feed flags, Graphics pane
shows ceilings), G-598-mac-2 Xcode proof.
Mac #540 already closed c577 — not redone.

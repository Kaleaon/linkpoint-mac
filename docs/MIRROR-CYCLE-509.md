# Mirror cycle 509 (macOS): thermal headroom

Android PR #316 (merge 16c8d69b) is CI tooling only
(SDK cache restore, batched Gradle calls, OpenSim
trigger) — no shell surface, nothing to mirror.
Fall-through target: PR #389 "Add proactive thermal
headroom forecasting and PerformanceHintManager
session" (merge 2fe085ab, 9 files), read exactly via
PAT (GH_LIMIT=1000000). PR #385 not needed.

Semantics (diff, not PR body): ThermalHeadroomTier
NORMAL / PRE_THROTTLE / THROTTLED from
PowerManager.getThermalHeadroom(10) (API 30+, polled
at most every 10 s, NaN/infinite/negative ignored)
plus currentThermalStatus; thresholds 0.75 / 0.90.
Pre-throttle steps the dynamic-resolution ceiling to
0.90 and caps optional post-FX while maintaining
target refresh; throttled (or battery saver) engages
0.50...0.72 scale, lightweight upscaling, post-FX
cap, and the 30 FPS eco step-down. ADPF
PerformanceHintManager.Session reports actual frame
work duration against a target of 1e9/targetFps ns.

Prior mac credit, untouched: GraphicsQualitySettings
(binary thermalThrottling on ProcessInfo .serious/
.critical, Low Power Mode, display monitor) and
MacAdaptiveFrameGovernor. No proactive tier,
resolution caps, poll policy, or frame-work ledger
existed — that was the gap.

Landed: MacThermalHeadroom509 policy + pinned
vectors (pbxproj 294/295), translated to macOS
parameters: macOS has no headroom-forecast API, so
ProcessInfo.thermalState .fair maps to PRE_THROTTLE
(the proactive step-down), .serious/.critical to
THROTTLED, and an optional host forecast value still
uses Android's exact 0.75/0.90 thresholds for
comparable telemetry. ADPF has no macOS twin; the
frame-work arm is a pure ledger (target duration,
actual reports, over-budget streak) for the Metal
loop / signposts. Menu-bar tier labels included.
Policy-only: no live ProcessInfo observer or
Metal-loop wiring faked. No entitlement change.

Defects recorded, not copied: Android's poller keeps
the last valid headroom forever when fresh readings
stay invalid (one stuck sensor pins the tier — here
the cache expires after 30 s); Android's hint
controller attempts session creation exactly once
(a transient factory failure disables hints for the
process life — here retry is due after 10 s).

Verification: swift_balance ([],0) x2 via vectors.py
import; python mirror PASS. UNVERIFIED-ON-APPLE
(no Xcode).

Catch-up: live wiring (thermalState observer +
notification, resolution/post-FX application in the
Metal loop, ledger feed); first Xcode run executes
pinnedVectors509().

Remote: 13335673f4b92e09a7a5b088dfdd4b5a94be193d
(parent 0f40923b fresh-read, tree 506f0969 verified
equal local/remote, PATCH 200, readback 4 files
+537/-0, tmp ref deleted).

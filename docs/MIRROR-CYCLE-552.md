# Mirror cycle 552 (macOS) — Android PR #574 planet/login themed + accessible hold pads

Target: newest Android improvement after eb0323c8 (PR #555)
up to remote head 1f95026f. That head is itself the PR #574
merge ("fix planet/login UI guardrail tests", first parent
8636112c): PlanetScreen.kt +85/-38, LoginScreen.kt +2/-3,
GroupAdminPanels.kt +9/-9, two guardrail tests +1/-1. Not
previously mirrored on macOS (no planet hold-pad contract at
ecb7555a); queue items #546/#549/#554 are behind this newest
landing, #555 is eb0323c8 itself.

Semantics: planet hold pads gain spoken descriptions
(Turn left/right, Look up/down, Strafe left/right, Move
forward/backward) and Held/Released state; physical press
holds, assistive activation pulses 180 ms; axis values
unchanged (yaw +/-0.03, pitch +/-0.02, strafe/forward +/-1,
tags unchanged). Leave/Fly outlined themed, Jump primary
themed; manifold login name field + Enter themed; eight
group-admin dialogs themed with panel shape, create-group
dismiss blocked while submitting.

Landed as a pure contract slice in macOS parameters
(mouse + keyboard/VoiceOver hold, per-window isolation for
multi-window scenes, menu-bar-mirrored Leave/Jump/Fly,
window-modal group sheets; never an iOS/Android copy):

- `Linkpoint/MacPlanetHold552.swift` — pad catalog,
  generation-token hold/pulse state machine, per-window
  bank, themed-control routing.
- `Linkpoint/MacPlanetHold552TestVectors.swift` — goldens.
- `Linkpoint.xcodeproj/project.pbxproj` — both files
  registered (A1B2C3D4...2E2/2E3).

Defects not copied: Android's pulse finally-block clobbers
a physical hold that cancels the pulse (stale generation is
a no-op here); no dispose release (teardown/focus-loss/
window-close release exactly once here); duplicate release
callbacks (transitions only); hard-coded English
descriptions (stable localization keys here).

Verification: swift_balance ([], 0) on both Swift files
(vectors.py import), python replica of the hold/pulse
state machine PASS (15 checks), pbxproj IDs unique.
No Xcode here — UNVERIFIED-ON-APPLE.

Catch-up: G-552-mac-1 live wiring (planet scene, login,
group sheets consuming the contract), G-552-mac-2
Xcode/Appetize proof. Shared-core candidate: hold/pulse
state machine belongs in linkpoint-base commonMain
eventually (not claimed, U-67 in flight). c511 + c519
flagged items untouched; mac-seed checkout untouched
(API landing).

Landed: db43149ece8a8f876e23f9e5f925b3e278a999cf (parent ecb7555a0c3468ad3357758f56c8017d99625f21, tree 298b4da50fa90d1bdf943c78a31569d15987e57b verified, 4 files).

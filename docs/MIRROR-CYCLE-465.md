# Mirror cycle 465 (macOS) — PR #119 agentPosition decouple

Date: 2026-12-11. Repo: Kaleaon/linkpoint-mac only. Base
untouched (U-67). No Xcode — Apple proof pending,
UNVERIFIED-ON-APPLE. Builds on remote ec8362ed (464 record).

## Target

Android PR #119 feature c3e6f7b53b067e919d1a2a8a49add502b7393321
"perf(session): decouple avatar position into
ViewerSession.agentPosition StateFlow" (17 files +256/-172,
merge a6144439, read exactly via PAT): RegionInfo becomes
static metadata only (position field deleted); position on
its own StateFlow<Vec3?> channel, nil reset on connect and
teardown; updated by enterSimulator initial position,
AgentMovementComplete, TeleportLocal and followOwnAvatar
(100 ms cadence, per-axis 0.01 m suppression, seated /
parented guard); readers switched and scoped (minimap /
autopilot HUD, world map, radar-scoped people, MCP bridge
+ test-runner, sound, area search, info, chat bar,
renderer); walking emits position with zero region-metadata
emissions. HEAD form credited (bb4ca31e / 052ce1a2+ assume
this shape), never the stale branch. Base-candidate; no
base edit.

## macOS translation

Per-session ObservableObject channel with two separately
published properties, so resizable multi-window SwiftUI
surfaces (minimap, map, radar; menu-bar driven, mouse +
keyboard) invalidate only on the channel they read. Never
an iOS copy.

- `MacAgentPosition.swift` (new): MacVec3_465;
  MacRegionMetadata465 (name/access/handle/waterHeight/
  terrain — no position field by construction);
  MacAgentPositionSource465 (four update sources);
  MacAgentPositionReader465 scoped-reader policy (position
  channel for minimap-autopilot/map/radar/MCP/sound/search/
  info/chat/renderer, breadcrumb on distinct non-blank
  (handle, name) only); MacAgentPositionPolicy465 (100 ms,
  0.01 m, defaults (128,128,30) / z 25, map self-fraction
  local/256 coerced 0...1 with 0.5 nil, map position text);
  MacAgentPositionChannel465 (nil reset connect/teardown,
  short-array guard, follow seated/parented + threshold
  suppression, metadata dedup, emission counters).
- `MinimapSessionAdapter.swift` (wired live): owns the
  channel; refresh(feed:) routes metadata (change-only)
  and position (follow suppression) through it, nil feed
  resets; account switch / disconnect reset teardown.
- `MacAgentPositionTestVectors.swift` (new):
  pinnedVectors465(), 25 checks transcribing the Android
  SessionRobustnessTest fixtures (AMC x=10, TeleportLocal
  100/90/40, follow 200/55/33, walk 120/80/25, jitter
  120.004/80.004/25.004 suppressed, step 121.5, zero
  metadata emissions while walking, teardown/connect nil).
  Socket cases excluded, values only.
- pbxproj IDs …216/…217 (fresh beyond …215; duplicate-
  definition audit clean, 642 definitions, no dups).

## Gaps

- G-465-1: base exposes no agentPosition verb/presenter
  yet (U-67) — enterSimulator/AgentMovementComplete/
  TeleportLocal feed points wait on that surface; minimap
  feed is the live wiring, nothing faked.
- G-465-2: map/radar/MCP/sound/search/info/chat/renderer
  readers are policy-pinned but their session feeds are
  not yet attached on macOS.
- G-465-3: first Xcode run must execute pinnedVectors465();
  Apple proof pending.

Verification: swift_balance ([],0) x3 via fixed vectors.py
import form; python mirror of walk/threshold PASS; vectors
pinned not executed, no Xcode. Disk 66 GB.

Remote: 08dc0e57a51789b17be93417e148cd4cbffa7306, tree
3168cccdc94695c1f1c3a1df5e0573cca9e21484 (verified equal
local/remote, parent ec8362ed, 5 files).

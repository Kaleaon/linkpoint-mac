# Mirror cycle 481 (macOS): monotonic circuit pings + AgentPause lifecycle

Android PR #233 (merge `164de5e84c78736d0624bc073993885ecad51ae3`,
head `203e0da701bb3c1ee709469abb50d9e06d312171`) mirrored as a
bounded macOS policy translation. Origin read via PAT `gh.py`
(PR file list + patches; `ViewerSession.kt`/`Wire.kt` at the merge
for defaults): `ViewerSession.kt`, `Circuit.kt`, `Wire.kt`,
`ViewerHost.kt`, `MonotonicCircuitAndPauseTest.kt`.

## Landed

- `Linkpoint/MacMonotonicCircuitPausePolicy.swift` — pure
  Foundation policy:
  - Constants/wire: ping interval 5 s, silence 10 s (2x), timeout
    5 s, max 3 unanswered; watchdog silence 60 s (strict >);
    pause debounce 10 s; AgentUpdate 100 ms active / 1 s idle /
    2 s paused. StartPingCheck High 1, CompletePingCheck High 2,
    AgentPause Low 78 (`0xFFFF004E`), AgentResume Low 79, reliable
    flag 0x40; pause/resume body agent+session UUID + serial u32
    LE; ping body id u8 + oldest-unacked u32 LE.
  - `MacPingScheduler`: probes at silence +10/+15/+20 s, timeout
    emitted once at +25 s; any valid packet resets anchor/count/
    timeout; matching pong earns RTT, stale pong does not (but
    receipt still resets — pinned Android sharp edge); ping id
    wraps 255→0; start/rebind reset; non-positive interval
    disables; custom silence/timeout/max honoured.
  - `MacAgentPauseLifecycle`: 10 s debounce (duplicate hide does
    not restart), one reliable AgentPause with shared serial,
    resume = AgentResume (next serial) + immediate AgentUpdate;
    brief hide cancels; hidden-while-disconnected arms on
    connect; disconnect drops timer and clears pause with no
    fictional resume; new-circuit reset re-arms while hidden.
  - macOS parameters (translation, not iOS copy): foreground =
    not hidden AND at least one window visible (occlusionState);
    inactive-but-visible on a second display never pauses;
    all-occluded/minimized/menu-bar-only is the pause candidate;
    `MacLifecycleSignal` classifies AppKit/NSWorkspace
    notifications (activation alone never recomputes). Sleep/wake
    is its own axis: monotonic source is ContinuousClock/
    mach_absolute_time (includes sleep; never Date), wake
    re-anchors ping silence, and a sleep >= 60 s reports
    long-sleep for host probe/rebind instead of a blind resume.
- `Linkpoint/MacMonotonicCircuitPausePolicyTestVectors.swift` —
  38 pinned vectors (`pinnedVectors481()`).
- `project.pbxproj` IDs 242/243.

Remote: linkpoint-mac main `e9a3c94d9f66b62c09f8376d4f1b2d0f71198123` (parent `e6e051b5`, tree `45145dae` == local, PATCH 200, head readback, tmp branch deleted 404).

## Verification

- `swift_balance` via import form from the Apple goal's
  `hidden_files/vectors.py`: `([], 0)` for both new Swift files
  (vectors.py never run whole).
- Python mirror of the ping scheduler (probe cadence, timeout
  once, revive, id wrap) PASS.
- No Xcode on this VM: **UNVERIFIED-ON-APPLE**. No socket tests run.

## Gaps / catch-up

- Base/host wiring: real UDP circuit ticking `MacPingScheduler`,
  NSApplication/NSWorkspace observers feeding visibility/sleep,
  AgentUpdate sender cadence, watchdog disconnect/rebind on
  ping-timeout and long-sleep wake.
- Xcode run of `pinnedVectors481()`.
- Android sharp edges pinned, not copied silently: stale-pong
  receipt reset; paused + active movement still 100 ms cadence.

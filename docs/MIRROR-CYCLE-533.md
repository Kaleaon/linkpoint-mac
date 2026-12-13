# Mirror cycle 533 (macOS): pause parity + handover coalescing

Android PR #373 "Fix ViewerSession sit-latch clock,
pause parity, and handover coalescing" (merge ace173b6;
5 files, +322/-62), read exactly via PAT gh.py
(GH_LIMIT=1000000, STATUS 200); Android head aaf71c41.

Semantics (diff, not PR body): (1) sit/stand/ground-sit
latches and pending-sit deadlines move from wall clock
to monotonicClock() (600 ms latch, 3 s transition
grace), ground-sit latch cleared on unconfirmed
timeout; (2) same-circuit rebind preserves AgentPause
parity (hidden: no resume, timer armed only if
unpaused/timerless/CONNECTED; visible+paused:
AgentResume with incremented shared serial between
UseCircuitCode and AgentUpdate), foregrounding outside
CONNECTED keeps agentPaused so the resume is owed on
reconnect, RECONNECTING -> CONNECTED syncs pause state
(resume if visible+paused, arm 10 s timer if
hidden+unpaused), new region circuit still resets;
(3) overlapping handovers coalesce via handoverPending:
second flap breaks the active probe wait and forces one
bounded follow-up rebind to the newest interface;
first probe timeout -> RECONNECTING + one retry, retry
timeout -> teardown + full reconnect; teardown clears
pending.

Prior mac credit, untouched: MacMonotonicCircuitPause
Policy + MacAgentPauseLifecycle (cycle 481 — wire ids,
monotonic rule, debounce, cadences, sleep/wake) carry
the pre-#373 defects (foreground-while-disconnected
clears pause; every rebind resets); no handover
coalescing existed. Nothing duplicated; constants
reused.

Landed: MacPauseHandover533 policy + 26 pinned vectors
(pbxproj 2C0/2C1), translated to macOS parameters:
foreground = any window visible and app not hidden
(Cmd-H / all minimized-occluded / menu-bar-only);
key-window switches never reach the machine; handover
source is NWPathMonitor interface change (Wi-Fi /
Ethernet / VPN), not cellular. Policy-only: no session
wiring faked. No entitlement change.

Defects recorded, not copied: (a) Android foreground
rebind clears agentPaused only if still foreground
after the resume send — backgrounding mid-send inverts
parity (flag paused, simulator resumed, no timer can
arm); here the flag clears on confirmResumeSent and
confirming while hidden arms the timer. (b)
syncAgentPauseOnConnected clears the flag before a
circuit?.send that may silently drop the resume; here
resumeInFlight holds the debt until host confirmation,
undelivered restores it for retry with a fresh serial.

Verification: swift_balance via vectors.py import
clean; python mirror of the machine PASS (26 checks).
UNVERIFIED-ON-APPLE (no Xcode).

Catch-up: sit-latch monotonic-clock slice (part 1 of
PR #373) not yet mirrored; live wiring (visibility
recompute across windows, NWPathMonitor handover,
circuit send/confirm hooks, retiring cycle-481 pause
decisions); first Xcode run executes
pinnedVectors533(). Note: local mac-seed main (ce947fe,
cycle 511) is not on the remote line — remote carried
520-532 without 511; this leg landed API-only on the
remote tree, mac-seed/staged queue untouched.

Remote: 95527486, tree 0d14eef9 (record-fill follows).
